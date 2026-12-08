defmodule SkillpathAi.Analysis.Graph do
  @moduledoc """
  Immutable skill dependency graph.

  Pure data structure: no database, no LLM, no process state. It is built from
  plain `%{id: _, name: _, parent_id: _}` maps (the shape of `skills.json`).

  Each skill's `parent_id` is its single prerequisite edge (decision D9): the
  parent is learned before the child. The structure is validated as a general
  DAG (unique ids, no dangling parents, no cycles) so that additional
  prerequisite edges can be added later without changing the algorithms.

  All orderings are deterministic: ties are broken by `{depth, name, id}`.
  """

  @enforce_keys [:skills, :children, :depths]
  defstruct [:skills, :children, :depths]

  @type id :: integer()
  @type skill :: %{id: id(), name: String.t(), parent_id: id() | nil}
  @type t :: %__MODULE__{
          skills: %{id() => skill()},
          children: %{id() => [id()]},
          depths: %{id() => non_neg_integer()}
        }
  @type error ::
          {:duplicate_id, id()}
          | {:dangling_parent, id(), id()}
          | {:cycle, [id()]}
          | :invalid_skill

  @doc """
  Builds a graph from a list of skill maps.

  Returns `{:error, reason}` for duplicate ids, parents that do not exist,
  cycles, or malformed entries.
  """
  @spec new([map()]) :: {:ok, t()} | {:error, error()}
  def new(skills) when is_list(skills) do
    with {:ok, normalized} <- normalize(skills),
         {:ok, by_id} <- index(normalized),
         :ok <- check_parents(by_id),
         children = build_children(by_id),
         {:ok, depths} <- compute_depths(by_id, children) do
      {:ok, %__MODULE__{skills: by_id, children: children, depths: depths}}
    end
  end

  @doc "Same as `new/1` but raises on invalid input."
  @spec new!([map()]) :: t()
  def new!(skills) do
    case new(skills) do
      {:ok, graph} -> graph
      {:error, reason} -> raise ArgumentError, "invalid skill graph: #{inspect(reason)}"
    end
  end

  @doc "Number of skills in the graph."
  @spec size(t()) :: non_neg_integer()
  def size(%__MODULE__{skills: skills}), do: map_size(skills)

  @doc "Fetches a skill by id."
  @spec fetch(t(), id()) :: {:ok, skill()} | :error
  def fetch(%__MODULE__{skills: skills}, id), do: Map.fetch(skills, id)

  @doc "Returns true if the skill exists."
  @spec member?(t(), id()) :: boolean()
  def member?(%__MODULE__{skills: skills}, id), do: Map.has_key?(skills, id)

  @doc "Depth of a skill (roots are 0)."
  @spec depth(t(), id()) :: {:ok, non_neg_integer()} | :error
  def depth(%__MODULE__{depths: depths}, id), do: Map.fetch(depths, id)

  @doc "All skills, ordered deterministically."
  @spec skills(t()) :: [skill()]
  def skills(%__MODULE__{} = graph) do
    graph.skills |> Map.keys() |> sort_ids(graph) |> Enum.map(&Map.fetch!(graph.skills, &1))
  end

  @doc "Direct prerequisite (parent) of a skill, or `nil` for roots and unknown ids."
  @spec parent(t(), id()) :: skill() | nil
  def parent(%__MODULE__{skills: skills}, id) do
    with {:ok, %{parent_id: parent_id}} when not is_nil(parent_id) <- Map.fetch(skills, id) do
      Map.fetch!(skills, parent_id)
    else
      _ -> nil
    end
  end

  @doc """
  Names from the root down to the skill, e.g. `["JavaScript", "Node.js", "Next.js"]`.
  Unknown ids return `[]`.
  """
  @spec path(t(), id()) :: [String.t()]
  def path(%__MODULE__{skills: skills} = graph, id) do
    case Map.fetch(skills, id) do
      {:ok, skill} ->
        ancestors = graph |> ancestors(id) |> Enum.reverse() |> Enum.map(&skills[&1].name)
        ancestors ++ [skill.name]

      :error ->
        []
    end
  end

  @doc """
  Ids of all transitive prerequisites of a skill, nearest first
  (parent, grandparent, ...). Unknown ids return `[]`.
  """
  @spec ancestors(t(), id()) :: [id()]
  def ancestors(%__MODULE__{skills: skills}, id), do: collect_ancestors(skills, id, [])

  @doc "Ids of all skills that transitively depend on the given skill, in topological order."
  @spec descendants(t(), id()) :: [id()]
  def descendants(%__MODULE__{} = graph, id) do
    graph
    |> collect_descendants(id)
    |> sort_topologically(graph)
  end

  @doc """
  Returns all skill ids in topological order: a skill always appears after
  its prerequisites. Deterministic (Kahn's algorithm, ties by `{depth, name, id}`).
  """
  @spec topological_order(t()) :: [id()]
  def topological_order(%__MODULE__{} = graph) do
    graph.skills |> Map.keys() |> sort_topologically(graph)
  end

  @doc """
  Sorts the given ids topologically with respect to the whole graph, so a
  prerequisite precedes its dependents even when an intermediate ancestor is
  not part of `ids`. Unknown ids are dropped.
  """
  @spec sort_topologically([id()], t()) :: [id()]
  def sort_topologically(ids, %__MODULE__{} = graph) do
    wanted = ids |> Enum.filter(&member?(graph, &1)) |> MapSet.new()
    graph |> kahn() |> Enum.filter(&MapSet.member?(wanted, &1))
  end

  # -- construction ---------------------------------------------------------

  defp normalize(skills) do
    Enum.reduce_while(skills, {:ok, []}, fn
      %{id: id, name: name, parent_id: parent_id}, {:ok, acc}
      when is_integer(id) and is_binary(name) and (is_integer(parent_id) or is_nil(parent_id)) ->
        {:cont, {:ok, [%{id: id, name: name, parent_id: parent_id} | acc]}}

      %{"id" => id, "name" => name, "parent_id" => parent_id}, {:ok, acc}
      when is_integer(id) and is_binary(name) and (is_integer(parent_id) or is_nil(parent_id)) ->
        {:cont, {:ok, [%{id: id, name: name, parent_id: parent_id} | acc]}}

      _other, _acc ->
        {:halt, {:error, :invalid_skill}}
    end)
    |> case do
      {:ok, acc} -> {:ok, Enum.reverse(acc)}
      error -> error
    end
  end

  defp index(skills) do
    Enum.reduce_while(skills, {:ok, %{}}, fn %{id: id} = skill, {:ok, acc} ->
      if Map.has_key?(acc, id),
        do: {:halt, {:error, {:duplicate_id, id}}},
        else: {:cont, {:ok, Map.put(acc, id, skill)}}
    end)
  end

  defp check_parents(by_id) do
    by_id
    |> Map.values()
    |> Enum.sort_by(& &1.id)
    |> Enum.find_value(:ok, fn
      %{parent_id: nil} ->
        nil

      %{id: id, parent_id: parent_id} ->
        if Map.has_key?(by_id, parent_id),
          do: nil,
          else: {:error, {:dangling_parent, id, parent_id}}
    end)
  end

  defp build_children(by_id) do
    Enum.reduce(by_id, %{}, fn
      {_id, %{parent_id: nil}}, acc -> acc
      {id, %{parent_id: parent_id}}, acc -> Map.update(acc, parent_id, [id], &[id | &1])
    end)
  end

  # Kahn-style traversal from the roots; whatever is never reached is on a cycle.
  defp compute_depths(by_id, children) do
    roots = for {id, %{parent_id: nil}} <- by_id, do: id
    depths = walk(roots, 0, children, %{})

    case Enum.sort(Map.keys(by_id) -- Map.keys(depths)) do
      [] -> {:ok, depths}
      unreachable -> {:error, {:cycle, unreachable}}
    end
  end

  defp walk([], _depth, _children, acc), do: acc

  defp walk(level, depth, children, acc) do
    acc = Enum.reduce(level, acc, &Map.put(&2, &1, depth))
    next = Enum.flat_map(level, &Map.get(children, &1, []))
    walk(next, depth + 1, children, acc)
  end

  # -- queries --------------------------------------------------------------

  defp collect_ancestors(skills, id, acc) do
    case Map.fetch(skills, id) do
      {:ok, %{parent_id: nil}} -> Enum.reverse(acc)
      {:ok, %{parent_id: parent_id}} -> collect_ancestors(skills, parent_id, [parent_id | acc])
      :error -> Enum.reverse(acc)
    end
  end

  defp collect_descendants(graph, id) do
    graph.children
    |> Map.get(id, [])
    |> Enum.flat_map(fn child -> [child | collect_descendants(graph, child)] end)
  end

  # Kahn's algorithm over the full graph with a deterministic ready-queue.
  defp kahn(%__MODULE__{} = graph) do
    ready =
      graph.skills
      |> Enum.filter(fn {_id, %{parent_id: p}} -> is_nil(p) end)
      |> Enum.map(&elem(&1, 0))
      |> sort_ids(graph)

    do_kahn(ready, graph, [])
  end

  defp do_kahn([], _graph, acc), do: Enum.reverse(acc)

  defp do_kahn([id | rest], graph, acc) do
    released = graph.children |> Map.get(id, []) |> sort_ids(graph)
    # Children become ready as soon as their (single) parent is emitted.
    do_kahn(merge_ready(rest, released, graph), graph, [id | acc])
  end

  defp merge_ready(ready, released, graph), do: sort_ids(ready ++ released, graph)

  defp sort_ids(ids, %__MODULE__{skills: skills, depths: depths}) do
    Enum.sort_by(ids, fn id -> {Map.fetch!(depths, id), Map.fetch!(skills, id).name, id} end)
  end
end
