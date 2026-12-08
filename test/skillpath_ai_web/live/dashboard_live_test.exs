defmodule SkillpathAiWeb.DashboardLiveTest do
  use SkillpathAiWeb.ConnCase

  import Phoenix.LiveViewTest
  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.{Goals, Learning, Profiles, Skills}

  test "redirects anonymous visitors to log in", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(conn, ~p"/dashboard")
  end

  describe "when logged in" do
    setup :register_and_log_in_user

    setup do
      Skills.clear_graph_cache()
      {:ok, _} = Skills.import_taxonomy()
      on_exit(&Skills.clear_graph_cache/0)
      :ok
    end

    test "shows the empty state", %{conn: conn} do
      {:ok, lv, html} = live(conn, ~p"/dashboard")
      assert html =~ "Dashboard"
      assert has_element?(lv, "#dashboard-empty")
    end

    test "renders a single account menu", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/dashboard")
      assert length(Regex.scan(~r{href="/users/log-out"}, html)) == 1
    end

    test "shows stats and a goal prompt once skills exist", %{conn: conn, scope: scope} do
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: 33, level: 2})
      {:ok, lv, _html} = live(conn, ~p"/dashboard")

      assert has_element?(lv, "#dashboard-stats", "Skills rated")
      assert has_element?(lv, "#dashboard-no-goals")
      refute has_element?(lv, "#dashboard-empty")
    end

    test "shows active goals with progress and the next step", %{conn: conn, scope: scope} do
      {:ok, goal} = Goals.create_goal(scope, %{title: "Full-stack", kind: :role})
      {:ok, _} = Goals.add_goal_skill(scope, goal, %{skill_id: 113, required_level: 3})
      {:ok, archived} = Goals.create_goal(scope, %{title: "Old goal", kind: :role})
      {:ok, _} = Goals.set_goal_status(scope, archived, :archived)
      {:ok, roadmap} = Learning.sync_roadmap(scope, goal)
      {[first | _], _} = Learning.list_steps(scope, roadmap)
      {:ok, _} = Learning.complete_step(scope, first.id)

      {:ok, lv, _html} = live(conn, ~p"/dashboard")

      assert has_element?(lv, "#dashboard-goal-#{goal.id}", "1 of 3 steps completed (33%)")
      assert has_element?(lv, "#dashboard-goal-#{goal.id}", "Next: Node.js")
      assert has_element?(lv, ~s(#dashboard-goal-#{goal.id} a[href="/goals/#{goal.id}/roadmap"]))
      refute has_element?(lv, "#dashboard-goal-#{archived.id}")
    end

    test "invites opening the roadmap when none was generated yet", %{conn: conn, scope: scope} do
      {:ok, goal} = Goals.create_goal(scope, %{title: "Fresh", kind: :role})
      {:ok, _} = Goals.add_goal_skill(scope, goal, %{skill_id: 33, required_level: 2})
      {:ok, lv, _html} = live(conn, ~p"/dashboard")
      assert has_element?(lv, "#dashboard-goal-#{goal.id}", "Open the roadmap to get started")
    end

    test "never shows another user's goals or progress", %{conn: conn} do
      other = user_scope_fixture()
      {:ok, theirs} = Goals.create_goal(other, %{title: "Secret plan", kind: :role})
      {:ok, _} = Goals.add_goal_skill(other, theirs, %{skill_id: 113, required_level: 3})
      Learning.sync_roadmap(other, theirs)

      {:ok, lv, html} = live(conn, ~p"/dashboard")
      refute html =~ "Secret plan"
      assert has_element?(lv, "#dashboard-empty")
    end
  end
end
