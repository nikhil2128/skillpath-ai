defmodule SkillpathAi.GraphGenerators do
  @moduledoc "StreamData generators shared by the analysis property tests."
  use ExUnitProperties

  @doc "Random forests: each node's parent is either nil or an earlier node. Ids are 1..n."
  def forest do
    gen all(parents <- list_of(one_of([constant(nil), integer(0..1000)]), max_length: 25)) do
      parents
      |> Enum.with_index(1)
      |> Enum.map(fn {raw, id} ->
        parent_id = if raw == nil or id == 1, do: nil, else: rem(raw, id - 1) + 1
        %{id: id, name: "skill-#{rem(id * 7, 5)}-#{id}", parent_id: parent_id}
      end)
    end
  end

  @doc "A forest plus random requirements (levels 1..4) and a random profile (levels 0..4) over its ids."
  def scenario do
    gen all(
          skills <- forest(),
          ids = Enum.map(skills, & &1.id),
          required <- subset(ids, 1..4),
          rated <- subset(ids, 0..4)
        ) do
      %{
        skills: skills,
        requirements: Map.new(required, fn {id, l} -> {id, %{level: l, reason: "r#{id}"}} end),
        profile: Map.new(rated)
      }
    end
  end

  # A random subset of ids paired with a level drawn from `levels`.
  defp subset([], _levels), do: constant([])

  defp subset(ids, levels) do
    ids
    |> Enum.map(fn id ->
      gen(all(keep <- boolean(), level <- integer(levels)), do: keep && {id, level})
    end)
    |> fixed_list()
    |> map(fn picks -> Enum.filter(picks, fn pick -> pick end) end)
  end
end
