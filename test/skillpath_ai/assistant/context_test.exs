defmodule SkillpathAi.Assistant.ContextTest do
  use SkillpathAi.DataCase, async: false

  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.Assistant.Context
  alias SkillpathAi.{Goals, Learning, Profiles, Skills}

  @javascript 7
  @node 33
  @next 113

  setup do
    Skills.clear_graph_cache()
    {:ok, _} = Skills.import_taxonomy()
    on_exit(&Skills.clear_graph_cache/0)

    scope = user_scope_fixture()

    {:ok, goal} =
      Goals.create_goal(scope, %{
        title: "Full-stack",
        kind: :role,
        description: "PRIVATE-GOAL-DESCRIPTION"
      })

    {:ok, _} =
      Goals.add_goal_skill(scope, goal, %{skill_id: @next, required_level: 3, reason: "UI work"})

    %{scope: scope, goal: goal}
  end

  test "describes the goal, gaps and roadmap with names only", %{scope: scope, goal: goal} do
    {:ok, context} = Context.build(scope, goal)

    assert context.goal == %{title: "Full-stack", kind: :role}
    assert context.summary.gaps == 3
    assert context.next == "JavaScript"
    assert context.eligible_next == ["JavaScript"]
    assert Enum.map(context.steps, & &1.skill) == ["JavaScript", "Node.js", "Next.js"]

    next = Enum.find(context.gaps, &(&1.skill == "Next.js"))

    assert %{
             kind: :required,
             current: 0,
             required: 3,
             reason: "UI work",
             required_label: "Advanced"
           } = next

    node = Enum.find(context.gaps, &(&1.skill == "Node.js"))
    assert %{kind: :prerequisite, needed_by: ["Next.js"]} = node
    assert context.focus == nil
  end

  test "contains no personal data, ids, notes or the goal description", %{
    scope: scope,
    goal: goal
  } do
    {:ok, _} =
      Profiles.create_user_skill(scope, %{
        skill_id: @javascript,
        level: 2,
        notes: "PRIVATE-NOTE-TEXT"
      })

    {:ok, context} = Context.build(scope, goal, history: [%{role: :user, content: "hello"}])
    dump = inspect(context, limit: :infinity, printable_limit: :infinity)

    refute dump =~ scope.user.email
    refute dump =~ scope.user.id
    refute dump =~ goal.id
    refute dump =~ "PRIVATE-NOTE-TEXT"
    refute dump =~ "PRIVATE-GOAL-DESCRIPTION"
    refute dump =~ "user_id"
  end

  test "reflects the profile: satisfied skills move to met", %{scope: scope, goal: goal} do
    {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @javascript, level: 1})
    {:ok, context} = Context.build(scope, goal)

    assert "JavaScript" in context.met
    refute Enum.any?(context.gaps, &(&1.skill == "JavaScript"))
    assert context.next == "Node.js"
  end

  describe "eligible_next" do
    test "only pending steps whose prerequisites are done", %{scope: scope, goal: goal} do
      {:ok, roadmap} = Learning.sync_roadmap(scope, goal)
      {steps, _} = Learning.list_steps(scope, roadmap)
      {:ok, _} = Learning.complete_step(scope, hd(steps).id)

      {:ok, context} = Context.build(scope, goal)
      assert context.eligible_next == ["Node.js"]
      assert context.next == "Node.js"
    end

    test "independent pending skills are all eligible", %{scope: scope, goal: goal} do
      {:ok, _} = Goals.add_goal_skill(scope, goal, %{skill_id: 92, required_level: 2})
      {:ok, context} = Context.build(scope, goal)
      assert Enum.sort(context.eligible_next) == ["JavaScript", "SQL"]
    end

    test "is empty when everything is completed", %{scope: scope, goal: goal} do
      {:ok, roadmap} = Learning.sync_roadmap(scope, goal)
      {steps, _} = Learning.list_steps(scope, roadmap)
      for s <- steps, do: {:ok, _} = Learning.complete_step(scope, s.id)

      {:ok, context} = Context.build(scope, goal)
      assert context.eligible_next == []
      assert context.next == nil
    end
  end

  describe "focus" do
    test "describes a skill from the gap report", %{scope: scope, goal: goal} do
      {:ok, context} = Context.build(scope, goal, focus_skill_id: @node)

      assert %{
               skill: "Node.js",
               path: ["JavaScript", "Node.js"],
               kind: :prerequisite,
               needed_by: ["Next.js"]
             } =
               context.focus
    end

    test "rejects skills outside the goal's report", %{scope: scope, goal: goal} do
      assert {:error, :unknown_skill} = Context.build(scope, goal, focus_skill_id: 92)
      assert {:error, :unknown_skill} = Context.build(scope, goal, focus_skill_id: 999_999)
    end
  end

  test "history is limited and trimmed", %{scope: scope, goal: goal} do
    history = for i <- 1..10, do: %{role: :user, content: String.duplicate("x", 2000) <> "#{i}"}
    {:ok, context} = Context.build(scope, goal, history: history)

    assert length(context.history) == 6
    assert Enum.all?(context.history, &(String.length(&1.content) == 1000))
  end

  test "refuses another user's goal", %{goal: goal} do
    assert_raise MatchError, fn -> Context.build(user_scope_fixture(), goal) end
  end
end
