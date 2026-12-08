defmodule SkillpathAiWeb.GoalLiveTest do
  use SkillpathAiWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.Goals
  alias SkillpathAi.Skills

  @node 33
  @javascript 7

  setup do
    Skills.clear_graph_cache()
    {:ok, _} = Skills.import_taxonomy()
    on_exit(&Skills.clear_graph_cache/0)
    :ok
  end

  defp goal!(scope, title \\ "Backend") do
    {:ok, goal} = Goals.create_goal(scope, %{title: title, kind: :role})
    goal
  end

  test "redirects anonymous visitors", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} =
             live(conn, ~p"/goals/#{Ecto.UUID.generate()}")
  end

  describe "when logged in" do
    setup :register_and_log_in_user

    test "shows details and an empty requirements state", %{conn: conn, scope: scope} do
      goal = goal!(scope)
      {:ok, lv, html} = live(conn, ~p"/goals/#{goal.id}")
      assert html =~ "Backend"
      assert has_element?(lv, "#requirements-empty")
    end

    test "shows template requirements with reasons", %{conn: conn, scope: scope} do
      {:ok, goal} = Goals.create_goal_from_template(scope, "devops-engineer")
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}")

      assert has_element?(lv, "#requirements", "Kubernetes")
      assert has_element?(lv, "#requirements", "The standard container orchestrator.")
      assert has_element?(lv, "#requirements", "3 · Advanced")
    end

    test "edits goal details", %{conn: conn, scope: scope} do
      goal = goal!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}")

      lv
      |> form("#goal-details-form", goal: %{title: "Senior Backend", kind: "project"})
      |> render_submit()

      assert Goals.get_goal(scope, goal.id).title == "Senior Backend"
      assert render(lv) =~ "Goal updated."
    end

    test "adds a requirement", %{conn: conn, scope: scope} do
      goal = goal!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}")

      lv
      |> form("#requirement-form",
        goal_skill: %{skill_id: @node, required_level: 3, reason: "Core of the role"}
      )
      |> render_submit()

      assert [%{skill_id: @node, required_level: 3}] = Goals.list_goal_skills(scope, goal)
      assert has_element?(lv, "#requirements", "Core of the role")
      refute has_element?(lv, "#requirements-empty")
      # Already required skills are no longer offered.
      refute has_element?(lv, ~s(#goal_skill_skill_id option[value="#{@node}"]))
      assert has_element?(lv, ~s(#goal_skill_skill_id option[value="#{@javascript}"]))
    end

    test "shows requirement validation errors", %{conn: conn, scope: scope} do
      goal = goal!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}")

      html = lv |> form("#requirement-form", goal_skill: %{required_level: ""}) |> render_submit()
      assert html =~ "can&#39;t be blank"
    end

    test "edits and removes a requirement", %{conn: conn, scope: scope} do
      goal = goal!(scope)
      {:ok, gs} = Goals.add_goal_skill(scope, goal, %{skill_id: @node, required_level: 2})
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}")

      lv |> element("#requirement-#{gs.id} button[phx-click=edit_req]") |> render_click()
      assert render(lv) =~ "Edit Node.js"
      lv |> form("#requirement-form", goal_skill: %{required_level: 4}) |> render_submit()
      assert has_element?(lv, "#requirement-#{gs.id}", "4 · Expert")

      lv |> element("#requirement-#{gs.id} button[phx-click=remove_req]") |> render_click()
      assert Goals.list_goal_skills(scope, goal) == []
      assert has_element?(lv, "#requirements-empty")
    end

    test "archives, restores and deletes", %{conn: conn, scope: scope} do
      goal = goal!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}")

      lv |> element("button", "Archive") |> render_click()
      assert Goals.get_goal(scope, goal.id).status == :archived
      lv |> element("button", "Restore") |> render_click()
      assert Goals.get_goal(scope, goal.id).status == :active

      lv |> element("button", "Delete") |> render_click()
      assert_redirect(lv, ~p"/goals")
      assert Goals.get_goal(scope, goal.id) == nil
    end

    test "another user's goal looks like a missing goal", %{conn: conn} do
      theirs = goal!(user_scope_fixture(), "Secret goal")

      assert {:error, {:live_redirect, %{to: "/goals", flash: flash}}} =
               live(conn, ~p"/goals/#{theirs.id}")

      assert flash["error"] == "That goal could not be found."

      assert {:error, {:live_redirect, %{to: "/goals"}}} = live(conn, ~p"/goals/not-a-uuid")
      assert Goals.get_goal(user_scope_fixture(), theirs.id) == nil
    end

    test "crafted events with foreign requirement ids change nothing", %{conn: conn, scope: scope} do
      mine = goal!(scope)
      other = user_scope_fixture()
      theirs = goal!(other, "Theirs")
      {:ok, foreign} = Goals.add_goal_skill(other, theirs, %{skill_id: @node, required_level: 2})

      {:ok, lv, _html} = live(conn, ~p"/goals/#{mine.id}")
      render_hook(lv, "remove_req", %{"id" => foreign.id})
      assert render(lv) =~ "That requirement could not be found."
      render_hook(lv, "edit_req", %{"id" => foreign.id})
      assert render(lv) =~ "That requirement could not be found."

      assert [_] = Goals.list_goal_skills(other, theirs)
    end
  end
end
