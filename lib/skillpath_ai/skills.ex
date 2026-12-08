defmodule SkillpathAi.Skills do
  @moduledoc """
  The skill taxonomy: a read-only catalogue imported from `skills.json`.

  The dependency graph is immutable data, so it is cached per node in
  `:persistent_term` and rebuilt after an import. Skills are shared by all
  users; there is no per-user data here.
  """

  import Ecto.Query, warn: false

  alias SkillpathAi.Analysis.Graph
  alias SkillpathAi.Repo
  alias SkillpathAi.Skills.{Importer, Skill}

  @graph_key {__MODULE__, :graph}

  @doc "Imports (or re-imports) the taxonomy from `skills.json` and refreshes the graph cache."
  @spec import_taxonomy() :: {:ok, non_neg_integer()} | {:error, term()}
  def import_taxonomy do
    with {:ok, count} <- Importer.import_taxonomy() do
      reload_graph()
      {:ok, count}
    end
  end

  @doc "All skills ordered by name."
  @spec list_skills() :: [Skill.t()]
  def list_skills, do: Repo.all(from s in Skill, order_by: [asc: s.name, asc: s.id])

  @doc "Fetches a skill by id."
  @spec get_skill(integer()) :: Skill.t() | nil
  def get_skill(id) when is_integer(id), do: Repo.get(Skill, id)

  @doc "The cached dependency graph, built from the database on first use."
  @spec graph() :: Graph.t()
  def graph do
    case :persistent_term.get(@graph_key, nil) do
      nil -> reload_graph()
      graph -> graph
    end
  end

  @doc "Rebuilds the graph from the database and refreshes the cache."
  @spec reload_graph() :: Graph.t()
  def reload_graph do
    graph =
      Skill
      |> select([s], %{id: s.id, name: s.name, parent_id: s.parent_id})
      |> Repo.all()
      |> Graph.new!()

    :persistent_term.put(@graph_key, graph)
    graph
  end

  @doc false
  def clear_graph_cache, do: :persistent_term.erase(@graph_key)
end
