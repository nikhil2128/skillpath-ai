defmodule SkillpathAi.Assistant.Context do
  @moduledoc """
  Builds the plain-data context for one assistant question.

  This is the **only** information that may be sent to an AI provider
  (AGENTS.md §8: provide only what each request needs). It deliberately has no
  user id, email, name, goal description or profile notes: just the goal title
  and kind, skill names, levels, the deterministic gap report and roadmap
  state, and the last few messages. Free text that a user wrote (requirement
  reasons, earlier messages) is passed as data and is untrusted.

  The same context feeds the deterministic fallback, so both paths describe
  exactly the same facts.
  """

  alias SkillpathAi.Analysis.{Gap, Graph}
  alias SkillpathAi.Goals.Goal
  alias SkillpathAi.Learning
  alias SkillpathAi.Profiles.UserSkill
  alias SkillpathAi.Skills

  @history_limit 6

  @type t :: %{
          goal: %{title: String.t(), kind: atom()},
          summary: map(),
          progress: map(),
          gaps: [map()],
          met: [String.t()],
          steps: [map()],
          next: String.t() | nil,
          eligible_next: [String.t()],
          focus: map() | nil,
          history: [%{role: atom(), content: String.t()}]
        }

  @doc """
  Builds the context for `goal`. `focus_skill_id` (optional) must be a skill that
  appears in the goal's gap report; `history` is a list of `%{role:, content:}`.
  """
  @spec build(SkillpathAi.Accounts.Scope.t(), Goal.t(), keyword()) ::
          {:ok, t()} | {:error, :unknown_skill | term()}
  def build(scope, %Goal{} = goal, opts \\ []) do
    graph = Skills.graph()

    with {:ok, report} <- Learning.gap_report(scope, goal),
         {:ok, roadmap} <- Learning.sync_roadmap(scope, goal),
         {:ok, focus} <- focus(report, graph, Keyword.get(opts, :focus_skill_id)) do
      {steps, _archived} = Learning.list_steps(scope, roadmap)
      names = Map.new(Graph.skills(graph), &{&1.id, &1.name})

      {:ok,
       %{
         goal: %{title: goal.title, kind: goal.kind},
         summary: report.summary,
         progress: Learning.progress(steps),
         gaps: report |> Gap.gaps() |> Enum.map(&gap_entry(&1, names)),
         met: report.items |> Enum.filter(&(&1.gap == 0)) |> Enum.map(& &1.name),
         steps: Enum.map(steps, &step_entry/1),
         next: steps |> Learning.next_step() |> then(&(&1 && &1.skill.name)),
         eligible_next: eligible_next(steps, graph),
         focus: focus,
         history: history(Keyword.get(opts, :history, []))
       }}
    end
  end

  @doc "Names of pending steps with no pending prerequisite in the plan: the only valid 'next skill' answers."
  @spec eligible_next([SkillpathAi.Learning.RoadmapStep.t()], Graph.t()) :: [String.t()]
  def eligible_next(steps, graph) do
    pending = steps |> Enum.filter(&(&1.status == :pending)) |> MapSet.new(& &1.skill_id)

    steps
    |> Enum.filter(&(&1.status == :pending))
    |> Enum.reject(fn step ->
      Enum.any?(Graph.ancestors(graph, step.skill_id), &MapSet.member?(pending, &1))
    end)
    |> Enum.map(& &1.skill.name)
  end

  defp gap_entry(item, names) do
    %{
      skill: item.name,
      kind: item.kind,
      status: item.status,
      current: item.current_level,
      current_label: UserSkill.level_label(item.current_level),
      required: item.required_level,
      required_label: UserSkill.level_label(item.required_level),
      gap: item.gap,
      reason: item.reason,
      needed_by: Enum.map(item.needed_by, &Map.fetch!(names, &1))
    }
  end

  defp step_entry(step) do
    %{
      position: step.position,
      skill: step.skill.name,
      status: step.status,
      from: step.from_level,
      target: step.target_level,
      effort_hours_estimate: step.effort_hours
    }
  end

  defp focus(_report, _graph, nil), do: {:ok, nil}

  defp focus(report, graph, skill_id) do
    case Enum.find(report.items, &(&1.skill_id == skill_id)) do
      nil ->
        {:error, :unknown_skill}

      item ->
        {:ok,
         %{
           skill: item.name,
           path: Graph.path(graph, skill_id),
           kind: item.kind,
           status: item.status,
           current: item.current_level,
           required: item.required_level,
           reason: item.reason,
           needed_by: Enum.map(item.needed_by, &elem(Graph.fetch(graph, &1), 1).name)
         }}
    end
  end

  defp history(messages) do
    messages
    |> Enum.take(-@history_limit)
    |> Enum.map(&%{role: &1.role, content: String.slice(&1.content, 0, 1000)})
  end
end
