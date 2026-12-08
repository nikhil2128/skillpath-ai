defmodule SkillpathAiWeb.SkillsLiveTest do
  use SkillpathAiWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.Profiles
  alias SkillpathAi.Skills

  @javascript 7
  @node 33

  setup do
    Skills.clear_graph_cache()
    {:ok, _} = Skills.import_taxonomy()
    on_exit(&Skills.clear_graph_cache/0)
    :ok
  end

  test "redirects anonymous visitors to log in", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(conn, ~p"/skills")
  end

  describe "when logged in" do
    setup :register_and_log_in_user

    test "the skill dropdown has a filter box wired to the SearchableSelect hook", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/skills")

      assert has_element?(lv, "input#user_skill_skill_id_search[type=search]:not([name])")
      assert has_element?(lv, "select#user_skill_skill_id[phx-hook=SearchableSelect]")
    end

    test "shows an empty state", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/skills")
      assert has_element?(lv, "#skills-empty")
      refute has_element?(lv, "#user-skills")
    end

    test "adds a skill", %{conn: conn, scope: scope} do
      {:ok, lv, _html} = live(conn, ~p"/skills")

      html =
        lv
        |> form("#user-skill-form",
          user_skill: %{skill_id: @node, level: 3, years_experience: "2.5", notes: "APIs"}
        )
        |> render_submit()

      assert html =~ "Added JavaScript › Node.js."
      assert [%{skill_id: @node, level: 3}] = Profiles.list_user_skills(scope)
      assert has_element?(lv, "#user-skills", "Node.js")
      assert has_element?(lv, "#user-skills", "3 · Advanced")
      assert has_element?(lv, "#user-skills", "2.5 years of experience")
      refute has_element?(lv, "#skills-empty")
    end

    test "offers only skills not already added", %{conn: conn, scope: scope} do
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @node, level: 1})
      {:ok, lv, _html} = live(conn, ~p"/skills")

      refute has_element?(lv, ~s(#user_skill_skill_id option[value="#{@node}"]))
      assert has_element?(lv, ~s(#user_skill_skill_id option[value="#{@javascript}"]))
    end

    test "shows validation errors on change and submit", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/skills")

      assert lv
             |> form("#user-skill-form", user_skill: %{years_experience: "99"})
             |> render_change() =~ "must be less than or equal to 60"

      html = lv |> form("#user-skill-form", user_skill: %{level: ""}) |> render_submit()
      assert html =~ "can&#39;t be blank"
    end

    test "edits a skill", %{conn: conn, scope: scope} do
      {:ok, us} = Profiles.create_user_skill(scope, %{skill_id: @node, level: 1})
      {:ok, lv, _html} = live(conn, ~p"/skills")

      html = lv |> element("#user-skill-#{us.id} button[phx-click=edit]") |> render_click()
      assert html =~ "Edit Node.js"
      # The skill itself is not editable.
      refute has_element?(lv, "#user_skill_skill_id")

      lv |> form("#user-skill-form", user_skill: %{level: 4}) |> render_submit()

      assert Profiles.get_user_skill(scope, us.id).level == 4
      assert has_element?(lv, "#user-skill-#{us.id}", "4 · Expert")
      assert has_element?(lv, "#user_skill_skill_id")
    end

    test "cancels editing", %{conn: conn, scope: scope} do
      {:ok, us} = Profiles.create_user_skill(scope, %{skill_id: @node, level: 1})
      {:ok, lv, _html} = live(conn, ~p"/skills")

      lv |> element("#user-skill-#{us.id} button[phx-click=edit]") |> render_click()
      assert render(lv) =~ "Edit Node.js"
      lv |> element("button[phx-click=cancel_edit]") |> render_click()
      assert render(lv) =~ "Add a skill"
    end

    test "removes a skill", %{conn: conn, scope: scope} do
      {:ok, us} = Profiles.create_user_skill(scope, %{skill_id: @node, level: 1})
      {:ok, lv, _html} = live(conn, ~p"/skills")

      lv |> element("#user-skill-#{us.id} button[phx-click=delete]") |> render_click()

      assert Profiles.list_user_skills(scope) == []
      assert has_element?(lv, "#skills-empty")
    end

    test "never shows or lets you touch another user's skills", %{conn: conn} do
      other = user_scope_fixture()
      {:ok, theirs} = Profiles.create_user_skill(other, %{skill_id: @javascript, level: 4})

      {:ok, lv, _html} = live(conn, ~p"/skills")
      refute has_element?(lv, "#user-skills")
      refute has_element?(lv, "#user-skill-#{theirs.id}")

      # Crafted events with a foreign id are rejected and change nothing.
      render_hook(lv, "delete", %{"id" => theirs.id})
      assert render(lv) =~ "That skill could not be found."
      render_hook(lv, "edit", %{"id" => theirs.id})
      assert render(lv) =~ "That skill could not be found."

      assert [_] = Profiles.list_user_skills(other)
    end

    test "ignores malformed ids", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/skills")
      render_hook(lv, "delete", %{"id" => "'; drop table user_skills; --"})
      assert render(lv) =~ "That skill could not be found."
    end
  end
end
