defmodule SkillpathAiWeb.GapLiveTest do
  use SkillpathAiWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.{Goals, Profiles, Skills}

  @javascript 7
  @node 33
  @next 113

  setup do
    Skills.clear_graph_cache()
    {:ok, _} = Skills.import_taxonomy()
    on_exit(&Skills.clear_graph_cache/0)
    :ok
  end

  defp goal!(scope, title \\ "Full-stack") do
    {:ok, goal} = Goals.create_goal(scope, %{title: title, kind: :role})
    goal
  end

  test "redirects anonymous visitors", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} =
             live(conn, ~p"/goals/#{Ecto.UUID.generate()}/gap")
  end

  describe "when logged in" do
    setup :register_and_log_in_user

    test "explains a goal with no requirements", %{conn: conn, scope: scope} do
      goal = goal!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/gap")
      assert has_element?(lv, "#gap-no-requirements")
      refute has_element?(lv, "#gap-summary")
    end

    test "lists gaps in learning order with reasons and prerequisites", %{
      conn: conn,
      scope: scope
    } do
      goal = goal!(scope)

      {:ok, _} =
        Goals.add_goal_skill(scope, goal, %{
          skill_id: @next,
          required_level: 3,
          reason: "Build the UI"
        })

      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/gap")

      assert has_element?(lv, "#gap-summary", "0/1")
      assert has_element?(lv, "#gap-open li", "JavaScript")
      assert has_element?(lv, "#gap-item-#{@next}", "Why: Build the UI")
      assert has_element?(lv, "#gap-item-#{@next}", "0 · Not familiar")
      assert has_element?(lv, "#gap-item-#{@next}", "3 · Advanced")
      assert has_element?(lv, "#gap-item-#{@node}", "Prerequisite for: Next.js")

      html = render(lv)

      positions =
        for id <- [@javascript, @node, @next],
            do: :binary.match(html, "gap-item-#{id}") |> elem(0)

      assert positions == Enum.sort(positions)
    end

    test "uses the current profile and shows met requirements", %{conn: conn, scope: scope} do
      goal = goal!(scope)
      {:ok, _} = Goals.add_goal_skill(scope, goal, %{skill_id: @next, required_level: 3})
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @javascript, level: 2})
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @next, level: 1})

      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/gap")

      assert has_element?(lv, "#gap-item-#{@next}", "Needs improvement")
      assert has_element?(lv, "#gap-item-#{@node}", "Missing")
      assert has_element?(lv, "#gap-met #gap-item-#{@javascript}", "JavaScript")
      refute has_element?(lv, "#gap-open #gap-item-#{@javascript}")
    end

    test "celebrates when every requirement is met", %{conn: conn, scope: scope} do
      goal = goal!(scope)
      {:ok, _} = Goals.add_goal_skill(scope, goal, %{skill_id: @next, required_level: 3})
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @next, level: 3})

      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/gap")
      assert has_element?(lv, "#gap-complete")
      refute has_element?(lv, "#gap-open")
    end

    test "is linked from the goal page", %{conn: conn, scope: scope} do
      goal = goal!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}")
      assert has_element?(lv, ~s(a[href="/goals/#{goal.id}/gap"]), "Gap analysis")
    end

    test "another user's goal looks like a missing goal", %{conn: conn} do
      theirs = goal!(user_scope_fixture(), "Secret")

      assert {:error, {:live_redirect, %{to: "/goals", flash: flash}}} =
               live(conn, ~p"/goals/#{theirs.id}/gap")

      assert flash["error"] == "That goal could not be found."
      assert {:error, {:live_redirect, %{to: "/goals"}}} = live(conn, ~p"/goals/garbage/gap")
    end
  end
end
