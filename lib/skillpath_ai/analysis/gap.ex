defmodule SkillpathAi.Analysis.Gap do
  @moduledoc """
  Deterministic skill gap analysis.

  A pure function of `(graph, requirements, profile, opts)`: no database, no
  clock, no LLM. The same inputs always produce the same report (D-series
  decisions D2, D9, D10).

  ## Rules

    1. `current(skill) = profile[skill] || 0` (an absent entry is level 0).
    2. For an explicit requirement, `gap = max(0, required - current)`.
    3. **Implied prerequisites.** For every explicit requirement that still
       has a gap, each of its ancestors in the dependency graph becomes an
       implied requirement at `prereq_min_level` (default 1, Beginner).
    4. **Demonstrated competence.** If an explicit requirement is already
       satisfied, its ancestors are *not* implied by it. Someone Advanced in
       Next.js is never told to learn Node.js because of Next.js.
    5. A skill that is both explicitly required and implied keeps its
       explicit reason and takes the higher of the two levels.
    6. Items are ordered topologically (prerequisites first), ties broken by
       `{depth, name, id}`.

  Satisfied implied prerequisites are kept in the report (status
  `:satisfied`) so callers can show a complete chain; use `gaps/1` for just
  the work that remains.
  """

  alias SkillpathAi.Analysis.Graph

  @default_prereq_min_level 1

  defmodule Item do
    @moduledoc "One skill in a gap report."
    @enforce_keys [:skill_id, :name, :required_level, :current_level, :gap, :status, :kind]
    defstruct [
      :skill_id,
      :name,
      :required_level,
      :current_level,
      :gap,
      :status,
      :kind,
      :reason,
      needed_by: []
    ]

    @type t :: %__MODULE__{
            skill_id: integer(),
            name: String.t(),
            required_level: 1..4,
            current_level: 0..4,
            gap: 0..4,
            status: :missing | :insufficient | :satisfied,
            kind: :required | :prerequisite,
            reason: String.t() | nil,
            needed_by: [integer()]
          }
  end

  defmodule Report do
    @moduledoc "Result of a gap analysis."
    @enforce_keys [:items, :summary]
    defstruct [:items, :summary]

    @type summary :: %{
            required: non_neg_integer(),
            satisfied: non_neg_integer(),
            gaps: non_neg_integer(),
            prerequisite_gaps: non_neg_integer(),
            total_gap_levels: non_neg_integer()
          }
    @type t :: %__MODULE__{items: [Item.t()], summary: summary()}
  end

  @type requirements :: %{integer() => %{level: integer(), reason: String.t() | nil}}
  @type profile :: %{integer() => integer()}
  @type error ::
          {:unknown_skills, [integer()]}
          | {:invalid_level, integer(), term()}
          | {:invalid_option, :prereq_min_level}

  @doc "The default minimum level an implied prerequisite must reach (Beginner)."
  def default_prereq_min_level, do: @default_prereq_min_level

  @doc """
  Analyses `requirements` against `profile`.

  Options: `:prereq_min_level` (1..4, default #{@default_prereq_min_level}).

  Returns `{:error, {:unknown_skills, ids}}` when a requirement is not in the
  graph and `{:error, {:invalid_level, skill_id, level}}` for levels outside
  1..4 (requirements) or 0..4 (profile).
  """
  @spec analyze(Graph.t(), requirements(), profile(), keyword()) ::
          {:ok, Report.t()} | {:error, error()}
  def analyze(%Graph{} = graph, requirements, profile, opts \\ []) do
    min_level = Keyword.get(opts, :prereq_min_level, @default_prereq_min_level)

    with :ok <- validate_min_level(min_level),
         :ok <- validate_requirements(graph, requirements),
         :ok <- validate_profile(profile) do
      {:ok, build(graph, requirements, profile, min_level)}
    end
  end

  @doc "Only the items that still need work (`gap > 0`), in learning order."
  @spec gaps(Report.t()) :: [Item.t()]
  def gaps(%Report{items: items}), do: Enum.filter(items, &(&1.gap > 0))

  # -- building -------------------------------------------------------------

  defp build(graph, requirements, profile, min_level) do
    current = fn id -> Map.get(profile, id, 0) end

    unsatisfied =
      requirements
      |> Map.keys()
      |> Enum.filter(&(requirements[&1].level > current.(&1)))

    # ancestor id => dependents (unsatisfied explicit requirements) that imply it
    implied =
      for dependent <- unsatisfied,
          ancestor <- Graph.ancestors(graph, dependent),
          reduce: %{} do
        acc -> Map.update(acc, ancestor, [dependent], &[dependent | &1])
      end

    ids = Enum.uniq(Map.keys(requirements) ++ Map.keys(implied))

    items =
      graph
      |> sort_ids(ids)
      |> Enum.map(&item(graph, &1, requirements, implied, current, min_level))

    %Report{items: items, summary: summarize(items)}
  end

  defp item(graph, id, requirements, implied, current, min_level) do
    explicit = Map.get(requirements, id)
    dependents = Map.get(implied, id, [])
    {:ok, %{name: name}} = Graph.fetch(graph, id)

    required_level =
      max(if(explicit, do: explicit.level, else: 0), if(dependents == [], do: 0, else: min_level))

    current_level = current.(id)
    gap = max(0, required_level - current_level)

    %Item{
      skill_id: id,
      name: name,
      required_level: required_level,
      current_level: current_level,
      gap: gap,
      status: status(gap, current_level),
      kind: if(explicit, do: :required, else: :prerequisite),
      reason: explicit && explicit.reason,
      needed_by: sort_ids(graph, dependents)
    }
  end

  defp status(0, _current), do: :satisfied
  defp status(_gap, 0), do: :missing
  defp status(_gap, _current), do: :insufficient

  defp summarize(items) do
    required = Enum.filter(items, &(&1.kind == :required))
    open = Enum.filter(items, &(&1.gap > 0))

    %{
      required: length(required),
      satisfied: Enum.count(required, &(&1.gap == 0)),
      gaps: length(open),
      prerequisite_gaps: Enum.count(open, &(&1.kind == :prerequisite)),
      total_gap_levels: open |> Enum.map(& &1.gap) |> Enum.sum()
    }
  end

  defp sort_ids(graph, ids), do: Graph.sort_topologically(ids, graph)

  # -- validation -----------------------------------------------------------

  defp validate_min_level(level) when level in 1..4, do: :ok
  defp validate_min_level(_), do: {:error, {:invalid_option, :prereq_min_level}}

  defp validate_requirements(graph, requirements) do
    unknown = requirements |> Map.keys() |> Enum.reject(&Graph.member?(graph, &1)) |> Enum.sort()

    cond do
      unknown != [] ->
        {:error, {:unknown_skills, unknown}}

      bad = Enum.find(Enum.sort(requirements), fn {_id, %{level: l}} -> l not in 1..4 end) ->
        {id, %{level: level}} = bad
        {:error, {:invalid_level, id, level}}

      true ->
        :ok
    end
  end

  defp validate_profile(profile) do
    case Enum.find(Enum.sort(profile), fn {_id, level} -> level not in 0..4 end) do
      nil -> :ok
      {id, level} -> {:error, {:invalid_level, id, level}}
    end
  end
end
