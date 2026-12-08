defmodule SkillpathAi.Analysis.Reconcile do
  @moduledoc """
  Reconciles an existing roadmap with a freshly planned one while preserving
  completed progress (decision D11).

  Pure: it takes plain maps and returns the actions to apply, so it can be
  tested without a database.

  Existing steps carry `completed_level`, the level target that was completed
  (`nil` if never completed). Rules, matched by `skill_id`:

    * planned and existing: refresh position/levels/reason/effort. Status is
      `:completed` when `completed_level >= target_level`, otherwise `:pending`
      (a raised target re-opens the step).
    * planned only: insert as `:pending`.
    * existing only: never completed, delete; completed, keep as `:archived`
      history.
  """

  @type existing :: %{
          required(:id) => term(),
          required(:skill_id) => integer(),
          required(:completed_level) => integer() | nil,
          optional(atom()) => term()
        }

  @type action ::
          {:insert, map()}
          | {:update, id :: term(), map()}
          | {:delete, id :: term()}

  @spec run([existing()], [map()]) :: [action()]
  def run(existing, planned) do
    by_skill = Map.new(existing, &{&1.skill_id, &1})
    planned_ids = MapSet.new(planned, & &1.skill_id)

    from_plan =
      Enum.map(planned, fn step ->
        case Map.get(by_skill, step.skill_id) do
          nil -> {:insert, Map.put(step, :status, :pending)}
          current -> {:update, current.id, Map.put(step, :status, status_for(current, step))}
        end
      end)

    leftovers =
      existing
      |> Enum.reject(&MapSet.member?(planned_ids, &1.skill_id))
      |> Enum.sort_by(& &1.skill_id)
      |> Enum.flat_map(fn
        %{completed_level: nil, id: id} -> [{:delete, id}]
        %{completed_level: _, id: id} -> [{:update, id, %{status: :archived}}]
      end)

    from_plan ++ leftovers
  end

  defp status_for(%{completed_level: level}, %{target_level: target})
       when is_integer(level) and level >= target,
       do: :completed

  defp status_for(_current, _step), do: :pending
end
