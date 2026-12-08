defmodule SkillpathAi.Skills.Importer do
  @moduledoc """
  Imports the skill taxonomy from `skills.json` into the `skills` table.

  The source file is embedded at compile time (so releases do not depend on
  its location). The data is validated with `SkillpathAi.Analysis.Graph`
  before anything is written, and the import is idempotent: running it again
  updates names/parents/depths in place and never duplicates rows.
  """

  alias SkillpathAi.Analysis.Graph
  alias SkillpathAi.Repo
  alias SkillpathAi.Skills.Skill

  @source Path.expand("../../../skills.json", __DIR__)
  @external_resource @source
  @taxonomy @source |> File.read!() |> Jason.decode!()

  @doc "The raw taxonomy as decoded from `skills.json`."
  @spec source() :: [map()]
  def source, do: @taxonomy

  @doc """
  Validates and upserts a taxonomy (defaults to `skills.json`) in one transaction.

  Returns `{:ok, count}` or `{:error, reason}` (e.g. `{:cycle, ids}`).
  """
  @spec import_taxonomy([map()]) :: {:ok, non_neg_integer()} | {:error, term()}
  def import_taxonomy(entries \\ @taxonomy) do
    with {:ok, graph} <- Graph.new(entries) do
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      Repo.transaction(fn ->
        # Parents first, so the self-referencing foreign key is always satisfied.
        graph
        |> Graph.topological_order()
        |> Enum.each(fn id ->
          {:ok, skill} = Graph.fetch(graph, id)
          {:ok, depth} = Graph.depth(graph, id)
          upsert(skill, depth, now)
        end)

        Graph.size(graph)
      end)
    end
  end

  defp upsert(skill, depth, now) do
    Repo.insert!(
      %Skill{
        id: skill.id,
        name: skill.name,
        parent_id: skill.parent_id,
        depth: depth,
        inserted_at: now,
        updated_at: now
      },
      on_conflict: {:replace, [:name, :parent_id, :depth, :updated_at]},
      conflict_target: :id
    )
  end
end
