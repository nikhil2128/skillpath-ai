defmodule SkillpathAi.Analysis.Effort do
  @moduledoc """
  Placeholder learning-effort estimate (decision D6).

  These hours are **our heuristic, not data**: they are not in `skills.json`
  and are not specific to any skill. The UI must label them as estimates.
  Each value is the assumed time to move up one proficiency level, so a step
  from level 1 to 3 costs `hours_to_reach(2) + hours_to_reach(3)`.
  """

  @hours_to_reach %{1 => 20, 2 => 40, 3 => 80, 4 => 120}

  @doc "Estimated hours to go from `from_level` to `target_level` (0..4). Zero if not an increase."
  @spec hours(0..4, 0..4) :: non_neg_integer()
  def hours(from_level, target_level)
      when from_level in 0..4 and target_level in 0..4 and target_level > from_level do
    (from_level + 1)..target_level |> Enum.map(&Map.fetch!(@hours_to_reach, &1)) |> Enum.sum()
  end

  def hours(from_level, target_level) when from_level in 0..4 and target_level in 0..4, do: 0
end
