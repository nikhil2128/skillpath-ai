defmodule SkillpathAi.Assistant.Fallback do
  @moduledoc """
  Deterministic answers built only from the analysis engine's facts.

  Used whenever the AI provider is unavailable, rate limited, disabled or
  returns something that fails validation (decision D13). It never needs the
  network and never contradicts the dependency graph, because it only
  restates the context.
  """

  alias SkillpathAi.Assistant.Context

  @type question :: :explain_gaps | :next_skill | :why_skill | :alternatives | :free_text

  @doc "Answer text for a question kind given the built context."
  @spec answer(question(), Context.t()) :: String.t()
  def answer(:explain_gaps, context), do: explain_gaps(context)
  def answer(:next_skill, context), do: next_skill(context)

  def answer(:why_skill, %{focus: focus} = context) when is_map(focus),
    do: why_skill(focus, context)

  def answer(:alternatives, %{focus: focus}) when is_map(focus), do: alternatives(focus)

  def answer(:free_text, context) do
    "I can't answer open questions right now, so here is where you stand.\n\n" <>
      explain_gaps(context) <> "\n\n" <> next_skill(context)
  end

  def answer(_kind, context), do: explain_gaps(context)

  defp explain_gaps(%{summary: %{required: 0}, goal: goal}) do
    "“#{goal.title}” has no required skills yet. Add some in the goal editor and I can explain your gaps."
  end

  defp explain_gaps(%{summary: %{gaps: 0} = summary, goal: goal}) do
    "You meet all #{summary.required} requirements for “#{goal.title}”. There are no skill gaps to close."
  end

  defp explain_gaps(%{gaps: gaps, summary: summary, goal: goal}) do
    required_gaps = Enum.filter(gaps, &(&1.kind == :required))
    prerequisites = Enum.filter(gaps, &(&1.kind == :prerequisite))

    biggest =
      required_gaps
      |> Enum.sort_by(&{-&1.gap, &1.skill})
      |> Enum.take(3)
      |> Enum.map_join(
        "\n",
        &"- #{&1.skill}: level #{&1.current} → #{&1.required} (#{&1.required_label})"
      )

    lines = [
      "For “#{goal.title}” you meet #{summary.satisfied} of #{summary.required} required skills. " <>
        "#{summary.gaps} #{plural(summary.gaps, "skill still needs", "skills still need")} work, " <>
        "#{summary.total_gap_levels} proficiency #{plural(summary.total_gap_levels, "level", "levels")} in total."
    ]

    lines = if biggest == "", do: lines, else: lines ++ ["Largest gaps:\n" <> biggest]

    lines =
      if prerequisites == [] do
        lines
      else
        names = Enum.map_join(prerequisites, ", ", & &1.skill)

        lines ++
          [
            "Prerequisites to learn first: #{names}. The dependency graph puts them ahead of the skills that build on them."
          ]
      end

    Enum.join(lines, "\n\n")
  end

  defp next_skill(%{next: nil, steps: []}) do
    "There is nothing to learn next: your roadmap has no steps."
  end

  defp next_skill(%{next: nil}) do
    "You have completed every step of your roadmap. Update My Skills to close the remaining gaps."
  end

  defp next_skill(%{next: next, steps: steps, gaps: gaps}) do
    step = Enum.find(steps, &(&1.skill == next))
    gap = Enum.find(gaps, &(&1.skill == next))

    base =
      "Learn #{next} next: from level #{step.from} to level #{step.target}, " <>
        "about #{step.effort_hours_estimate} hours (a rough estimate)."

    why =
      cond do
        gap && gap.reason ->
          " Why: #{gap.reason}"

        gap && gap.needed_by != [] ->
          " It is a prerequisite for #{Enum.join(gap.needed_by, ", ")}."

        true ->
          ""
      end

    base <> why
  end

  defp why_skill(focus, %{goal: goal}) do
    where = "It sits under #{Enum.join(focus.path, " › ")} in the skill graph."

    role =
      case focus do
        %{kind: :required, reason: reason} when is_binary(reason) ->
          "“#{focus.skill}” is required for “#{goal.title}” at level #{focus.required}. Why: #{reason}"

        %{kind: :required} ->
          "“#{focus.skill}” is required for “#{goal.title}” at level #{focus.required}."

        %{kind: :prerequisite, needed_by: [_ | _] = needed_by} ->
          "“#{focus.skill}” is a prerequisite for #{Enum.join(needed_by, ", ")}, which you need for “#{goal.title}”."

        _ ->
          "“#{focus.skill}” is part of the plan for “#{goal.title}”."
      end

    status =
      if focus.status == :satisfied,
        do: "You already meet this (level #{focus.current}).",
        else: "You are at level #{focus.current}; the goal needs level #{focus.required}."

    Enum.join([role, where, status], " ")
  end

  defp alternatives(focus) do
    """
    Ways to learn #{focus.skill} beyond a tutorial:
    - Build a small project that uses #{focus.skill} end to end.
    - Read the official documentation and recreate its examples from memory.
    - Follow a structured course, then apply it to something of your own.
    - Practise with small exercises and ask for code review.
    These are general suggestions, not tailored to your history.\
    """
  end

  defp plural(1, one, _many), do: one
  defp plural(_n, _one, many), do: many
end
