defmodule SkillpathAiWeb.RoadmapLiveTest do
  use SkillpathAiWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.{Goals, Learning, Profiles, Skills}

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

  defp goal_with_next!(scope) do
    goal = goal!(scope)

    {:ok, _} =
      Goals.add_goal_skill(scope, goal, %{
        skill_id: @next,
        required_level: 3,
        reason: "Build the UI"
      })

    goal
  end

  defp step_id(scope, goal, skill_id) do
    {:ok, roadmap} = Learning.sync_roadmap(scope, goal)
    {active, archived} = Learning.list_steps(scope, roadmap)
    Enum.find(active ++ archived, &(&1.skill_id == skill_id)).id
  end

  test "redirects anonymous visitors", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} =
             live(conn, ~p"/goals/#{Ecto.UUID.generate()}/roadmap")
  end

  describe "when logged in" do
    setup :register_and_log_in_user

    test "explains a goal with no requirements", %{conn: conn, scope: scope} do
      goal = goal!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/roadmap")
      assert has_element?(lv, "#roadmap-no-requirements")
      refute has_element?(lv, "#roadmap-steps")
    end

    test "shows ordered steps with reasons, effort estimate, builds-on and resources", %{
      conn: conn,
      scope: scope
    } do
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/roadmap")

      assert has_element?(lv, "#roadmap-progress", "0%")
      assert has_element?(lv, "#roadmap-progress", "~180 h")
      assert has_element?(lv, "#next-step", "JavaScript")

      html = render(lv)
      ids = for id <- [@javascript, @node, @next], do: step_id(scope, goal, id)
      positions = for id <- ids, do: :binary.match(html, "step-#{id}") |> elem(0)
      assert positions == Enum.sort(positions)

      next_id = hd(tl(tl(ids)))
      assert has_element?(lv, "#step-#{next_id}", "Why: Build the UI")
      assert has_element?(lv, "#step-#{next_id}", "(estimate)")
      assert has_element?(lv, "#step-#{next_id}", "Builds on: JavaScript › Node.js")

      assert has_element?(
               lv,
               "#step-#{next_id} a[rel='noopener noreferrer'][target=_blank]",
               "Official documentation"
             )

      assert has_element?(lv, "#step-#{hd(ids)}", "prerequisite for Next.js")
    end

    test "completing a step updates progress and the next step but not the profile", %{
      conn: conn,
      scope: scope
    } do
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/roadmap")
      id = step_id(scope, goal, @javascript)

      lv |> element("#step-#{id} button", "Mark completed") |> render_click()

      assert has_element?(lv, "#roadmap-progress", "1 of 3 steps completed")
      assert has_element?(lv, "#next-step", "Node.js")
      assert has_element?(lv, "#step-#{id}", "Completed")
      assert Profiles.list_user_skills(scope) == []
    end

    test "after completing, asks before changing the profile; yes updates it (D3)", %{
      conn: conn,
      scope: scope
    } do
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/roadmap")
      id = step_id(scope, goal, @javascript)

      lv |> element("#step-#{id} button", "Mark completed") |> render_click()
      assert has_element?(lv, "#profile-prompt", "Update My Skills to")
      assert has_element?(lv, "#profile-prompt", "JavaScript")
      assert Profiles.list_user_skills(scope) == []

      lv |> element("#profile-prompt button", "Update my skill") |> render_click()

      refute has_element?(lv, "#profile-prompt")
      assert %{@javascript => 1} = Profiles.levels_by_skill(scope)
      # The gap closed, so the completed step moved to "Completed earlier".
      assert has_element?(lv, "#roadmap-archived", "JavaScript")
      refute has_element?(lv, "#roadmap-steps #step-#{id}")
      assert has_element?(lv, "#roadmap-archived #step-#{id}")
    end

    test "'Not now' leaves the profile untouched", %{conn: conn, scope: scope} do
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/roadmap")
      id = step_id(scope, goal, @javascript)

      lv |> element("#step-#{id} button", "Mark completed") |> render_click()
      lv |> element("#profile-prompt button", "Not now") |> render_click()

      refute has_element?(lv, "#profile-prompt")
      assert Profiles.list_user_skills(scope) == []
      assert has_element?(lv, "#step-#{id}", "Completed")
    end

    test "the prompt names the step just completed and its target level", %{
      conn: conn,
      scope: scope
    } do
      goal = goal_with_next!(scope)
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @next, level: 1})
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/roadmap")

      lv
      |> element("#step-#{step_id(scope, goal, @next)} button", "Mark completed")
      |> render_click()

      assert has_element?(lv, "#profile-prompt", "Next.js")
      assert has_element?(lv, "#profile-prompt", "3 · Advanced")

      lv |> element("#profile-prompt button", "Update my skill") |> render_click()
      assert %{@next => 3} = Profiles.levels_by_skill(scope)
    end

    test "the client cannot choose which skill or level the prompt updates", %{
      conn: conn,
      scope: scope
    } do
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/roadmap")

      # No prompt is active: a forged event does nothing.
      render_hook(lv, "update_profile", %{"skill_id" => @next, "level" => 4})
      assert Profiles.list_user_skills(scope) == []

      id = step_id(scope, goal, @javascript)
      lv |> element("#step-#{id} button", "Mark completed") |> render_click()
      render_hook(lv, "update_profile", %{"skill_id" => @next, "level" => 4})

      # The server-held prompt (JavaScript, level 1) wins over forged params.
      assert Profiles.levels_by_skill(scope) == %{@javascript => 1}
    end

    test "a completed step can be undone", %{conn: conn, scope: scope} do
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/roadmap")
      id = step_id(scope, goal, @javascript)

      lv |> element("#step-#{id} button", "Mark completed") |> render_click()
      lv |> element("#step-#{id} button", "Undo") |> render_click()

      assert has_element?(lv, "#roadmap-progress", "0 of 3 steps completed")
      refute has_element?(lv, "#profile-prompt")
    end

    test "recalculates when requirements change and keeps completed steps", %{
      conn: conn,
      scope: scope
    } do
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/roadmap")
      id = step_id(scope, goal, @node)
      lv |> element("#step-#{id} button", "Mark completed") |> render_click()

      {:ok, _} = Goals.add_goal_skill(scope, goal, %{skill_id: 92, required_level: 2})
      {:ok, lv2, _html} = live(conn, ~p"/goals/#{goal.id}/roadmap")

      assert has_element?(lv2, "#step-#{id}", "Completed")
      assert has_element?(lv2, "#roadmap-progress", "1 of 4 steps completed")
    end

    test "celebrates when every requirement is already met", %{conn: conn, scope: scope} do
      goal = goal_with_next!(scope)
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @next, level: 3})
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/roadmap")
      assert has_element?(lv, "#roadmap-nothing-to-learn")
      refute has_element?(lv, "#roadmap-steps")
    end

    test "is linked from the goal and gap pages", %{conn: conn, scope: scope} do
      goal = goal!(scope)
      {:ok, lv, _} = live(conn, ~p"/goals/#{goal.id}")
      assert has_element?(lv, ~s(a[href="/goals/#{goal.id}/roadmap"]))
      {:ok, lv, _} = live(conn, ~p"/goals/#{goal.id}/gap")
      assert has_element?(lv, ~s(a[href="/goals/#{goal.id}/roadmap"]))
    end

    test "another user's goal and steps are out of reach", %{conn: conn, scope: scope} do
      other = user_scope_fixture()
      theirs = goal_with_next!(other)
      their_step = step_id(other, theirs, @javascript)

      assert {:error, {:live_redirect, %{to: "/goals", flash: flash}}} =
               live(conn, ~p"/goals/#{theirs.id}/roadmap")

      assert flash["error"] == "That goal could not be found."

      mine = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{mine.id}/roadmap")
      render_hook(lv, "complete", %{"id" => their_step})
      assert render(lv) =~ "That step could not be found."
      assert %{status: :pending} = Learning.get_step(other, their_step)
    end
  end
end
