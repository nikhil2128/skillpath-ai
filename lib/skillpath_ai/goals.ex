defmodule SkillpathAi.Goals do
  @moduledoc """
  Goals and their skill requirements.

  Every function takes the authenticated `%Scope{}` first. A goal is only
  reachable through a query filtered by `scope.user.id`, and requirements are
  only reachable through such a goal, so one user can never read or change
  another user's data. Client-supplied ids are lookup keys, never authority.
  """

  import Ecto.Query, warn: false

  alias Ecto.Multi
  alias SkillpathAi.Accounts.Scope
  alias SkillpathAi.Goals.{Goal, GoalSkill, Templates}
  alias SkillpathAi.Repo

  # Upper bound per user: protects storage and the pages that list goals.
  @max_goals 25

  @doc "Maximum number of goals (active and archived) a user may have."
  def max_goals, do: @max_goals

  ## Goals

  @doc """
  The user's goals with a `skill_count`, active first, newest first.
  Computed with one grouped query (no N+1).
  """
  @spec list_goals(Scope.t()) :: [Goal.t()]
  def list_goals(%Scope{user: user}) do
    Repo.all(
      from g in Goal,
        left_join: gs in assoc(g, :goal_skills),
        where: g.user_id == ^user.id,
        group_by: g.id,
        order_by: [asc: g.status, desc: g.inserted_at, desc: g.id],
        select: %{g | skill_count: count(gs.id)}
    )
  end

  @doc "Fetches one of the user's goals, or `nil` (also for foreign or malformed ids)."
  @spec get_goal(Scope.t(), term()) :: Goal.t() | nil
  def get_goal(%Scope{user: user}, id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id) do
      Repo.one(from g in Goal, where: g.id == ^uuid and g.user_id == ^user.id)
    else
      :error -> nil
    end
  end

  @doc "A goal's requirements with skills preloaded, ordered by skill name."
  @spec list_goal_skills(Scope.t(), Goal.t()) :: [GoalSkill.t()]
  def list_goal_skills(%Scope{} = scope, %Goal{} = goal) do
    true = owned?(scope, goal)

    Repo.all(
      from gs in GoalSkill,
        join: s in assoc(gs, :skill),
        where: gs.goal_id == ^goal.id,
        order_by: [asc: s.name, asc: s.id],
        preload: [skill: s]
    )
  end

  @doc "Requirements as `%{skill_id => %{level: 1..4, reason: String.t() | nil}}` for the engine."
  @spec requirements(Scope.t(), Goal.t()) :: %{
          integer() => %{level: 1..4, reason: String.t() | nil}
        }
  def requirements(%Scope{} = scope, %Goal{} = goal) do
    true = owned?(scope, goal)

    from(gs in GoalSkill,
      where: gs.goal_id == ^goal.id,
      select: {gs.skill_id, %{level: gs.required_level, reason: gs.reason}}
    )
    |> Repo.all()
    |> Map.new()
  end

  @doc "Creates a custom goal."
  @spec create_goal(Scope.t(), map()) :: {:ok, Goal.t()} | {:error, Ecto.Changeset.t()}
  def create_goal(%Scope{user: user} = scope, attrs) do
    changeset = Goal.changeset(%Goal{user_id: user.id}, attrs)

    if goal_limit_reached?(scope) do
      {:error, limit_error(changeset)}
    else
      Repo.insert(changeset)
    end
  end

  @doc """
  Creates a goal from a curated template, copying its requirements in one
  transaction. Returns `{:error, :unknown_template}` for an unknown key.
  """
  @spec create_goal_from_template(Scope.t(), String.t()) ::
          {:ok, Goal.t()} | {:error, :unknown_template | Ecto.Changeset.t()}
  def create_goal_from_template(%Scope{user: user} = scope, key) do
    case Templates.get(key) do
      nil -> {:error, :unknown_template}
      template -> insert_template_goal(scope, user, template)
    end
  end

  defp insert_template_goal(scope, user, template) do
    changeset =
      Goal.changeset(%Goal{user_id: user.id, template_key: template.key}, %{
        title: template.title,
        kind: template.kind,
        description: template.description
      })

    if goal_limit_reached?(scope) do
      {:error, limit_error(changeset)}
    else
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      Multi.new()
      |> Multi.insert(:goal, changeset)
      |> Multi.run(:requirements, fn repo, %{goal: goal} ->
        rows =
          for req <- template.skills do
            %{
              id: Ecto.UUID.generate(),
              goal_id: goal.id,
              skill_id: req.skill_id,
              required_level: req.required_level,
              reason: req.reason,
              origin: :template,
              inserted_at: now,
              updated_at: now
            }
          end

        {count, _} = repo.insert_all(GoalSkill, rows)
        {:ok, count}
      end)
      |> Repo.transaction()
      |> case do
        {:ok, %{goal: goal}} -> {:ok, goal}
        {:error, _step, changeset, _changes} -> {:error, changeset}
      end
    end
  end

  @doc "Updates the user's own goal (title, kind, description)."
  @spec update_goal(Scope.t(), Goal.t(), map()) :: {:ok, Goal.t()} | {:error, Ecto.Changeset.t()}
  def update_goal(%Scope{} = scope, %Goal{} = goal, attrs) do
    true = owned?(scope, goal)
    goal |> Goal.changeset(attrs) |> Repo.update()
  end

  @doc "Archives or restores a goal (`:archived` or `:active`)."
  @spec set_goal_status(Scope.t(), Goal.t(), :active | :archived) ::
          {:ok, Goal.t()} | {:error, Ecto.Changeset.t()}
  def set_goal_status(%Scope{} = scope, %Goal{} = goal, status)
      when status in [:active, :archived] do
    true = owned?(scope, goal)
    goal |> Goal.status_changeset(status) |> Repo.update()
  end

  @doc "Deletes the user's own goal and its requirements."
  @spec delete_goal(Scope.t(), Goal.t()) :: {:ok, Goal.t()}
  def delete_goal(%Scope{} = scope, %Goal{} = goal) do
    true = owned?(scope, goal)
    Repo.delete(goal)
  end

  @doc "Changeset for goal forms."
  @spec change_goal(Scope.t(), Goal.t(), map()) :: Ecto.Changeset.t()
  def change_goal(%Scope{} = scope, %Goal{} = goal, attrs \\ %{}) do
    true = owned?(scope, goal) or is_nil(goal.id)
    Goal.changeset(goal, attrs)
  end

  ## Requirements

  @doc "Fetches a requirement belonging to one of the user's goals, or `nil`."
  @spec get_goal_skill(Scope.t(), Goal.t(), term()) :: GoalSkill.t() | nil
  def get_goal_skill(%Scope{} = scope, %Goal{} = goal, id) do
    true = owned?(scope, goal)

    with {:ok, uuid} <- Ecto.UUID.cast(id) do
      Repo.one(
        from gs in GoalSkill,
          where: gs.id == ^uuid and gs.goal_id == ^goal.id,
          preload: [:skill]
      )
    else
      :error -> nil
    end
  end

  @doc "Adds a required skill to the goal."
  @spec add_goal_skill(Scope.t(), Goal.t(), map()) ::
          {:ok, GoalSkill.t()} | {:error, Ecto.Changeset.t()}
  def add_goal_skill(%Scope{} = scope, %Goal{} = goal, attrs) do
    true = owned?(scope, goal)

    %GoalSkill{goal_id: goal.id, origin: :user}
    |> GoalSkill.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Changes a requirement's level or reason (never its skill)."
  @spec update_goal_skill(Scope.t(), Goal.t(), GoalSkill.t(), map()) ::
          {:ok, GoalSkill.t()} | {:error, Ecto.Changeset.t()}
  def update_goal_skill(%Scope{} = scope, %Goal{} = goal, %GoalSkill{} = goal_skill, attrs) do
    true = owned?(scope, goal) and goal_skill.goal_id == goal.id
    goal_skill |> GoalSkill.update_changeset(attrs) |> Repo.update()
  end

  @doc "Removes a requirement from the goal."
  @spec remove_goal_skill(Scope.t(), Goal.t(), GoalSkill.t()) :: {:ok, GoalSkill.t()}
  def remove_goal_skill(%Scope{} = scope, %Goal{} = goal, %GoalSkill{} = goal_skill) do
    true = owned?(scope, goal) and goal_skill.goal_id == goal.id
    Repo.delete(goal_skill)
  end

  @doc "Changeset for requirement forms. `kind` is `:create` or `:update`."
  @spec change_goal_skill(Scope.t(), Goal.t(), GoalSkill.t(), map(), :create | :update) ::
          Ecto.Changeset.t()
  def change_goal_skill(
        %Scope{} = scope,
        %Goal{} = goal,
        %GoalSkill{} = gs,
        attrs \\ %{},
        kind \\ :update
      ) do
    true = owned?(scope, goal) and gs.goal_id == goal.id

    case kind do
      :create -> GoalSkill.create_changeset(gs, attrs)
      :update -> GoalSkill.update_changeset(gs, attrs)
    end
  end

  ## Helpers

  defp owned?(%Scope{user: user}, %Goal{user_id: user_id}), do: user.id == user_id

  defp goal_limit_reached?(%Scope{user: user}) do
    Repo.aggregate(from(g in Goal, where: g.user_id == ^user.id), :count) >= @max_goals
  end

  defp limit_error(changeset) do
    changeset
    |> Ecto.Changeset.add_error(:title, "you have reached the limit of #{@max_goals} goals")
    |> Map.put(:action, :insert)
  end
end
