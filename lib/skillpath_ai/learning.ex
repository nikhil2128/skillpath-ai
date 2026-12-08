defmodule SkillpathAi.Learning do
  @moduledoc """
  Gap reports, roadmaps and progress for a user's goals.

  Loads the user's requirements and profile through their own contexts (so
  scoping and authorization are enforced there) and hands plain data to the
  pure `SkillpathAi.Analysis` engine. No LLM is involved.

  There is one live roadmap per goal (decision D11). `sync_roadmap/2`
  recomputes the plan from the current requirements and profile and reconciles
  the stored steps in one transaction, preserving completed progress.
  Completing a step never changes the user's profile (decision D3).
  """

  import Ecto.Query, warn: false

  alias SkillpathAi.Accounts.Scope
  alias SkillpathAi.Analysis.{Gap, Reconcile, RoadmapPlanner}
  alias SkillpathAi.Goals
  alias SkillpathAi.Goals.Goal
  alias SkillpathAi.Learning.{Roadmap, RoadmapStep}
  alias SkillpathAi.Profiles
  alias SkillpathAi.Repo
  alias SkillpathAi.Skills

  @step_fields [
    :position,
    :from_level,
    :target_level,
    :kind,
    :reason,
    :needed_by,
    :effort_hours,
    :status
  ]

  ## Gap analysis

  @doc """
  The gap report for one of the user's goals, using the current profile.

  Raises if the goal belongs to another user.
  """
  @spec gap_report(Scope.t(), Goal.t()) :: {:ok, Gap.Report.t()} | {:error, Gap.error()}
  def gap_report(%Scope{} = scope, %Goal{} = goal) do
    requirements = Goals.requirements(scope, goal)
    profile = Profiles.levels_by_skill(scope)
    Gap.analyze(Skills.graph(), requirements, profile)
  end

  ## Roadmaps

  @doc "The goal's stored roadmap, or `nil` if it has not been generated yet."
  @spec get_roadmap(Scope.t(), Goal.t()) :: Roadmap.t() | nil
  def get_roadmap(%Scope{user: user} = scope, %Goal{} = goal) do
    true = owned?(scope, goal)
    Repo.one(from r in Roadmap, where: r.goal_id == ^goal.id and r.user_id == ^user.id)
  end

  @doc """
  Brings the goal's roadmap up to date with its requirements and the user's
  profile, creating it on first use. Idempotent: if nothing changed it does not write.
  """
  @spec sync_roadmap(Scope.t(), Goal.t()) :: {:ok, Roadmap.t()} | {:error, Gap.error()}
  def sync_roadmap(%Scope{} = scope, %Goal{} = goal) do
    with {:ok, report} <- gap_report(scope, goal) do
      planned = RoadmapPlanner.plan(report)
      hash = plan_hash(planned)

      case get_roadmap(scope, goal) do
        %Roadmap{inputs_hash: ^hash} = roadmap -> {:ok, roadmap}
        _stale_or_missing -> {:ok, write_roadmap(scope, goal, planned, hash)}
      end
    end
  end

  @doc """
  The roadmap's steps with skills preloaded, as `{active, archived}`.
  Active steps (pending and completed) are in learning order; archived steps
  are completed steps whose skill is no longer part of the plan.
  """
  @spec list_steps(Scope.t(), Roadmap.t()) :: {[RoadmapStep.t()], [RoadmapStep.t()]}
  def list_steps(%Scope{user: user}, %Roadmap{} = roadmap) do
    steps =
      Repo.all(
        from s in RoadmapStep,
          join: sk in assoc(s, :skill),
          where: s.roadmap_id == ^roadmap.id and s.user_id == ^user.id,
          order_by: [asc: s.position, asc: s.id],
          preload: [skill: sk]
      )

    Enum.split_with(steps, &(&1.status != :archived))
  end

  @doc "Marks one of the user's pending steps completed. Does not touch the profile."
  @spec complete_step(Scope.t(), term()) :: {:ok, RoadmapStep.t()} | {:error, :not_found}
  def complete_step(%Scope{} = scope, id) do
    case get_step(scope, id) do
      %RoadmapStep{status: :pending} = step ->
        step
        |> Ecto.Changeset.change(
          status: :completed,
          completed_level: step.target_level,
          completed_at: DateTime.utc_now() |> DateTime.truncate(:second)
        )
        |> Repo.update()

      _ ->
        {:error, :not_found}
    end
  end

  @doc "Re-opens one of the user's completed steps."
  @spec reopen_step(Scope.t(), term()) :: {:ok, RoadmapStep.t()} | {:error, :not_found}
  def reopen_step(%Scope{} = scope, id) do
    case get_step(scope, id) do
      %RoadmapStep{status: :completed} = step ->
        step
        |> Ecto.Changeset.change(status: :pending, completed_level: nil, completed_at: nil)
        |> Repo.update()

      _ ->
        {:error, :not_found}
    end
  end

  @doc "Fetches one of the user's steps (any status), or `nil` for foreign or malformed ids."
  @spec get_step(Scope.t(), term()) :: RoadmapStep.t() | nil
  def get_step(%Scope{user: user}, id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id) do
      Repo.one(
        from s in RoadmapStep,
          where: s.id == ^uuid and s.user_id == ^user.id,
          preload: [:skill]
      )
    else
      :error -> nil
    end
  end

  ## Progress

  @doc "Progress over a list of active steps."
  @spec progress([RoadmapStep.t()]) :: %{
          total: non_neg_integer(),
          completed: non_neg_integer(),
          percent: 0..100,
          remaining_hours: non_neg_integer()
        }
  def progress(steps) do
    total = length(steps)
    completed = Enum.count(steps, &(&1.status == :completed))

    remaining_hours =
      steps |> Enum.filter(&(&1.status == :pending)) |> Enum.map(& &1.effort_hours) |> Enum.sum()

    percent = if total == 0, do: 0, else: div(completed * 100, total)
    %{total: total, completed: completed, percent: percent, remaining_hours: remaining_hours}
  end

  @doc "The next recommended step: the first pending one in learning order."
  @spec next_step([RoadmapStep.t()]) :: RoadmapStep.t() | nil
  def next_step(steps), do: Enum.find(steps, &(&1.status == :pending))

  @doc """
  Progress and next step for every goal that already has a roadmap, in two
  queries: `%{goal_id => %{total:, completed:, percent:, next: %{skill_id:, name:, target_level:} | nil}}`.
  """
  @spec goal_progress(Scope.t()) :: %{Ecto.UUID.t() => map()}
  def goal_progress(%Scope{user: user}) do
    counts =
      Repo.all(
        from s in RoadmapStep,
          join: r in Roadmap,
          on: r.id == s.roadmap_id,
          where: s.user_id == ^user.id and s.status in [:pending, :completed],
          group_by: r.goal_id,
          select: {r.goal_id, count(s.id), filter(count(s.id), s.status == :completed)}
      )

    next_steps =
      from(s in RoadmapStep,
        join: r in Roadmap,
        on: r.id == s.roadmap_id,
        join: sk in assoc(s, :skill),
        where: s.user_id == ^user.id and s.status == :pending,
        distinct: r.goal_id,
        order_by: [asc: r.goal_id, asc: s.position],
        select: {r.goal_id, %{skill_id: s.skill_id, name: sk.name, target_level: s.target_level}}
      )
      |> Repo.all()
      |> Map.new()

    Map.new(counts, fn {goal_id, total, completed} ->
      percent = if total == 0, do: 0, else: div(completed * 100, total)

      {goal_id,
       %{total: total, completed: completed, percent: percent, next: Map.get(next_steps, goal_id)}}
    end)
  end

  ## Internals

  defp write_roadmap(%Scope{user: user} = scope, goal, planned, hash) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    {:ok, roadmap} =
      Repo.transaction(fn ->
        # Serialise concurrent syncs of the same goal (e.g. static + connected LiveView mounts).
        Repo.one!(from g in Goal, where: g.id == ^goal.id, lock: "FOR UPDATE", select: g.id)

        roadmap =
          get_roadmap(scope, goal) ||
            Repo.insert!(%Roadmap{
              user_id: user.id,
              goal_id: goal.id,
              inputs_hash: hash,
              generated_at: now
            })

        existing =
          Repo.all(
            from s in RoadmapStep,
              where: s.roadmap_id == ^roadmap.id,
              select: %{id: s.id, skill_id: s.skill_id, completed_level: s.completed_level}
          )

        existing
        |> Reconcile.run(planned)
        |> Enum.each(&apply_action(&1, roadmap, user, now))

        roadmap
        |> Ecto.Changeset.change(inputs_hash: hash, generated_at: now)
        |> Repo.update!()
      end)

    roadmap
  end

  defp apply_action({:insert, step}, roadmap, user, now) do
    row =
      step
      |> Map.take([:skill_id | @step_fields])
      |> Map.merge(%{
        id: Ecto.UUID.generate(),
        roadmap_id: roadmap.id,
        user_id: user.id,
        inserted_at: now,
        updated_at: now
      })

    {1, _} = Repo.insert_all(RoadmapStep, [row])
  end

  defp apply_action({:update, id, attrs}, _roadmap, _user, now) do
    set = attrs |> Map.take(@step_fields) |> Map.to_list() |> Keyword.put(:updated_at, now)
    {1, _} = Repo.update_all(from(s in RoadmapStep, where: s.id == ^id), set: set)
  end

  defp apply_action({:delete, id}, _roadmap, _user, _now) do
    {1, _} = Repo.delete_all(from(s in RoadmapStep, where: s.id == ^id))
  end

  defp plan_hash(planned) do
    :crypto.hash(:sha256, :erlang.term_to_binary(planned)) |> Base.encode16(case: :lower)
  end

  defp owned?(%Scope{user: user}, %Goal{user_id: user_id}), do: user.id == user_id
end
