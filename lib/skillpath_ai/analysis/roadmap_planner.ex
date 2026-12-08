defmodule SkillpathAi.Analysis.RoadmapPlanner do
  @moduledoc """
  Turns a gap report into an ordered learning plan.

  Pure and deterministic. The plan contains one step per skill that still has
  a gap, raising it from its current level to the required level. Order comes
  from the gap report, which is the graph's topological order, so a prerequisite
  always precedes the skills that depend on it, even when an intermediate
  ancestor is already satisfied.
  """

  alias SkillpathAi.Analysis.{Effort, Gap}

  @type step :: %{
          skill_id: integer(),
          position: pos_integer(),
          from_level: 0..4,
          target_level: 1..4,
          kind: :required | :prerequisite,
          reason: String.t() | nil,
          needed_by: [integer()],
          effort_hours: non_neg_integer()
        }

  @doc "Plans the steps for a report. `position` starts at 1."
  @spec plan(Gap.Report.t()) :: [step()]
  def plan(%Gap.Report{} = report) do
    report
    |> Gap.gaps()
    |> Enum.with_index(1)
    |> Enum.map(fn {item, position} ->
      %{
        skill_id: item.skill_id,
        position: position,
        from_level: item.current_level,
        target_level: item.required_level,
        kind: item.kind,
        reason: item.reason,
        needed_by: item.needed_by,
        effort_hours: Effort.hours(item.current_level, item.required_level)
      }
    end)
  end
end
