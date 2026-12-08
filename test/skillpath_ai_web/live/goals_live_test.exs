defmodule SkillpathAiWeb.GoalsLiveTest do
  use SkillpathAiWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.Goals
  alias SkillpathAi.Skills

  setup do
    Skills.clear_graph_cache()
    {:ok, _} = Skills.import_taxonomy()
    on_exit(&Skills.clear_graph_cache/0)
    :ok
  end

  test "redirects anonymous visitors", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(conn, ~p"/goals")
  end

  describe "goals list" do
    setup :register_and_log_in_user

    test "shows an empty state and the templates", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/goals")
      assert has_element?(lv, "#goals-empty")
      assert has_element?(lv, "#template-devops-engineer", "DevOps Engineer")
    end

    test "creates a goal from a template and navigates to it", %{conn: conn, scope: scope} do
      {:ok, lv, _html} = live(conn, ~p"/goals")

      lv
      |> element("#template-frontend-engineer button", "Use template")
      |> render_click()

      [goal] = Goals.list_goals(scope)
      assert_redirect(lv, ~p"/goals/#{goal.id}")
      assert goal.template_key == "frontend-engineer"
      assert goal.skill_count > 0
    end

    test "creates a custom goal", %{conn: conn, scope: scope} do
      {:ok, lv, _html} = live(conn, ~p"/goals")

      lv
      |> form("#goal-form", goal: %{title: "Learn Elixir", kind: "stack"})
      |> render_submit()

      [goal] = Goals.list_goals(scope)
      assert goal.title == "Learn Elixir"
      assert_redirect(lv, ~p"/goals/#{goal.id}")
    end

    test "shows validation errors", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/goals")

      assert lv |> form("#goal-form", goal: %{title: "x"}) |> render_change() =~
               "should be at least 2"

      assert lv |> form("#goal-form", goal: %{title: ""}) |> render_submit() =~
               "can&#39;t be blank"
    end

    test "lists own goals only, including archived ones", %{conn: conn, scope: scope} do
      {:ok, mine} = Goals.create_goal(scope, %{title: "Mine", kind: :role})
      {:ok, _} = Goals.set_goal_status(scope, mine, :archived)
      {:ok, theirs} = Goals.create_goal(user_scope_fixture(), %{title: "Theirs", kind: :role})

      {:ok, lv, _html} = live(conn, ~p"/goals")
      assert has_element?(lv, "#goal-#{mine.id}", "Archived")
      refute has_element?(lv, "#goal-#{theirs.id}")
      refute render(lv) =~ "Theirs"
    end

    test "unknown templates are rejected", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/goals")
      render_hook(lv, "use_template", %{"key" => "nope"})
      assert render(lv) =~ "That template does not exist."
    end
  end
end
