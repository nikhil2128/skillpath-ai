defmodule SkillpathAi.Assistant.FallbackTest do
  use SkillpathAi.DataCase, async: false

  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.Assistant.{Context, Fallback}
  alias SkillpathAi.{Goals, Learning, Skills}

  @node 33
  @next 113

  setup do
    Skills.clear_graph_cache()
    {:ok, _} = Skills.import_taxonomy()
    on_exit(&Skills.clear_graph_cache/0)
    scope = user_scope_fixture()
    {:ok, goal} = Goals.create_goal(scope, %{title: "Full-stack", kind: :role})
    %{scope: scope, goal: goal}
  end

  defp context!(scope, goal, opts \\ []) do
    {:ok, context} = Context.build(scope, goal, opts)
    context
  end

  defp with_next!(scope, goal),
    do:
      {:ok, _} =
        Goals.add_goal_skill(scope, goal, %{skill_id: @next, required_level: 3, reason: "UI work"})

  test "explain_gaps with no requirements", %{scope: scope, goal: goal} do
    assert Fallback.answer(:explain_gaps, context!(scope, goal)) =~ "has no required skills yet"
  end

  test "explain_gaps summarises gaps and prerequisites", %{scope: scope, goal: goal} do
    with_next!(scope, goal)
    text = Fallback.answer(:explain_gaps, context!(scope, goal))

    assert text =~ "you meet 0 of 1 required skills"
    assert text =~ "3 skills still need work"
    assert text =~ "- Next.js: level 0 → 3 (Advanced)"
    assert text =~ "Prerequisites to learn first: JavaScript, Node.js"
  end

  test "explain_gaps when nothing is missing", %{scope: scope, goal: goal} do
    with_next!(scope, goal)
    {:ok, _} = SkillpathAi.Profiles.create_user_skill(scope, %{skill_id: @next, level: 4})
    assert Fallback.answer(:explain_gaps, context!(scope, goal)) =~ "You meet all 1 requirements"
  end

  test "next_skill names the first step with effort and reason", %{scope: scope, goal: goal} do
    with_next!(scope, goal)
    text = Fallback.answer(:next_skill, context!(scope, goal))

    assert text =~ "Learn JavaScript next: from level 0 to level 1"
    assert text =~ "20 hours (a rough estimate)"
    assert text =~ "prerequisite for Next.js"
  end

  test "next_skill shows the requirement's own reason when there is one", %{
    scope: scope,
    goal: goal
  } do
    with_next!(scope, goal)
    {:ok, roadmap} = Learning.sync_roadmap(scope, goal)
    {steps, _} = Learning.list_steps(scope, roadmap)
    for s <- Enum.take(steps, 2), do: {:ok, _} = Learning.complete_step(scope, s.id)

    assert Fallback.answer(:next_skill, context!(scope, goal)) =~
             "Learn Next.js next: from level 0 to level 3"

    assert Fallback.answer(:next_skill, context!(scope, goal)) =~ "Why: UI work"
  end

  test "next_skill edge cases", %{scope: scope, goal: goal} do
    assert Fallback.answer(:next_skill, context!(scope, goal)) =~ "your roadmap has no steps"

    with_next!(scope, goal)
    {:ok, roadmap} = Learning.sync_roadmap(scope, goal)
    {steps, _} = Learning.list_steps(scope, roadmap)
    for s <- steps, do: {:ok, _} = Learning.complete_step(scope, s.id)
    assert Fallback.answer(:next_skill, context!(scope, goal)) =~ "completed every step"
  end

  test "why_skill explains required and prerequisite skills", %{scope: scope, goal: goal} do
    with_next!(scope, goal)

    required = Fallback.answer(:why_skill, context!(scope, goal, focus_skill_id: @next))
    assert required =~ "“Next.js” is required for “Full-stack” at level 3. Why: UI work"
    assert required =~ "JavaScript › Node.js › Next.js"
    assert required =~ "You are at level 0; the goal needs level 3."

    prerequisite = Fallback.answer(:why_skill, context!(scope, goal, focus_skill_id: @node))
    assert prerequisite =~ "prerequisite for Next.js"
  end

  test "alternatives are generic and honest about it", %{scope: scope, goal: goal} do
    with_next!(scope, goal)
    text = Fallback.answer(:alternatives, context!(scope, goal, focus_skill_id: @next))
    assert text =~ "Ways to learn Next.js"
    assert text =~ "not tailored to your history"
  end

  test "free text answers with a plan summary instead of guessing", %{scope: scope, goal: goal} do
    with_next!(scope, goal)
    text = Fallback.answer(:free_text, context!(scope, goal))
    assert text =~ "can't answer open questions right now"
    assert text =~ "Learn JavaScript next"
  end

  test "is deterministic", %{scope: scope, goal: goal} do
    with_next!(scope, goal)
    context = context!(scope, goal)
    assert Fallback.answer(:explain_gaps, context) == Fallback.answer(:explain_gaps, context)
  end
end
