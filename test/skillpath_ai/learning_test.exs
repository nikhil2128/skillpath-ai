defmodule SkillpathAi.LearningTest do
  use SkillpathAi.DataCase, async: false

  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.{Goals, Learning, Profiles, Skills}

  @javascript 7
  @node 33
  @next 113

  setup do
    Skills.clear_graph_cache()
    {:ok, _} = Skills.import_taxonomy()
    on_exit(&Skills.clear_graph_cache/0)

    scope = user_scope_fixture()
    {:ok, goal} = Goals.create_goal(scope, %{title: "Full-stack", kind: :role})

    {:ok, _} =
      Goals.add_goal_skill(scope, goal, %{skill_id: @next, required_level: 3, reason: "UI"})

    %{scope: scope, goal: goal}
  end

  test "analyses the goal against the user's profile", %{scope: scope, goal: goal} do
    {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @javascript, level: 2})
    {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @next, level: 1})

    assert {:ok, report} = Learning.gap_report(scope, goal)

    assert [
             %{skill_id: @javascript, status: :satisfied, kind: :prerequisite},
             %{skill_id: @node, status: :missing, kind: :prerequisite},
             %{skill_id: @next, status: :insufficient, gap: 2, reason: "UI"}
           ] = report.items
  end

  test "reflects profile changes immediately", %{scope: scope, goal: goal} do
    {:ok, before} = Learning.gap_report(scope, goal)
    assert before.summary.gaps == 3

    {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @next, level: 4})
    {:ok, after_} = Learning.gap_report(scope, goal)
    assert after_.summary.gaps == 0
  end

  test "only the user's own profile is used", %{scope: scope, goal: goal} do
    other = user_scope_fixture()
    {:ok, _} = Profiles.create_user_skill(other, %{skill_id: @next, level: 4})

    {:ok, report} = Learning.gap_report(scope, goal)
    assert report.summary.gaps == 3
  end

  test "refuses to analyse another user's goal", %{goal: goal} do
    assert_raise MatchError, fn -> Learning.gap_report(user_scope_fixture(), goal) end
  end
end
