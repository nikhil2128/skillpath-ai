defmodule SkillpathAiWeb.AssistantLiveTest do
  use SkillpathAiWeb.ConnCase, async: false

  @moduletag :capture_log

  import Phoenix.LiveViewTest
  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.Assistant
  alias SkillpathAi.Assistant.Guard
  alias SkillpathAi.{Goals, Skills}

  @node 33
  @next 113

  @good ~s({"answer": "Start with JavaScript.", "next_skill": "JavaScript"})

  setup do
    Skills.clear_graph_cache()
    {:ok, _} = Skills.import_taxonomy()
    Guard.reset()
    original = Application.get_env(:skillpath_ai, Assistant)

    on_exit(fn ->
      Application.put_env(:skillpath_ai, Assistant, original)
      Application.delete_env(:skillpath_ai, :test_provider_response)
      Skills.clear_graph_cache()
      Guard.reset()
    end)

    :ok
  end

  defp goal_with_next!(scope) do
    {:ok, goal} = Goals.create_goal(scope, %{title: "Full-stack", kind: :role})

    {:ok, _} =
      Goals.add_goal_skill(scope, goal, %{skill_id: @next, required_level: 3, reason: "UI work"})

    goal
  end

  defp configure(overrides) do
    config = Application.get_env(:skillpath_ai, Assistant)
    Application.put_env(:skillpath_ai, Assistant, Keyword.merge(config, overrides))
  end

  test "redirects anonymous visitors", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} =
             live(conn, ~p"/goals/#{Ecto.UUID.generate()}/assistant")
  end

  describe "when logged in" do
    setup :register_and_log_in_user

    test "shows an empty state and the AI notice", %{conn: conn, scope: scope} do
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")

      assert has_element?(lv, "#assistant-empty")
      assert has_element?(lv, "#assistant-mode", "advisory")
      assert has_element?(lv, "#assistant-mode", "never by the AI")
    end

    test "says so when the AI is not configured", %{conn: conn, scope: scope} do
      configure(api_key: nil)
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")
      assert has_element?(lv, "#assistant-mode", "not configured")
    end

    test "answers a quick question with AI output", %{conn: conn, scope: scope} do
      Application.put_env(:skillpath_ai, :test_provider_response, {:ok, @good})
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")

      lv |> element("button", "What should I learn next?") |> render_click()
      html = render_async(lv)

      assert html =~ "What should I learn next?"
      assert html =~ "Start with JavaScript."
      assert has_element?(lv, "#messages", "AI assistant")
      refute has_element?(lv, "#assistant-thinking")
      refute has_element?(lv, "#assistant-empty")
    end

    test "shows a thinking indicator and blocks double submits while waiting", %{
      conn: conn,
      scope: scope
    } do
      test = self()

      Application.put_env(:skillpath_ai, :test_provider_response, fn _request, _opts ->
        send(test, {:provider_started, self()})

        receive do
          :release -> {:ok, @good}
        end
      end)

      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")

      lv |> element("button", "Explain my gaps") |> render_click()
      assert_receive {:provider_started, provider}
      assert has_element?(lv, "#assistant-thinking")
      assert has_element?(lv, ~s(button[disabled]), "Explain my gaps")

      # A second question while one is pending is ignored.
      render_hook(lv, "ask", %{"kind" => "next_skill"})
      refute_receive {:provider_started, _}, 50

      send(provider, :release)
      html = render_async(lv)

      refute has_element?(lv, "#assistant-thinking")
      assert html =~ "Start with JavaScript."
      assert length(Assistant.list_messages(scope, goal)) == 2
    end

    test "falls back to offline guidance when the provider fails", %{conn: conn, scope: scope} do
      Application.put_env(:skillpath_ai, :test_provider_response, {:error, :timeout})
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")

      lv |> element("button", "Explain my gaps") |> render_click()
      html = render_async(lv)

      assert html =~ "you meet 0 of 1 required skills"
      assert has_element?(lv, "#messages", "Offline guidance")
      refute html =~ "timeout"
    end

    test "answers questions about a chosen skill", %{conn: conn, scope: scope} do
      Application.put_env(:skillpath_ai, :test_provider_response, {:error, :network})
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")

      assert has_element?(lv, ~s(button[disabled]), "Why does it matter?")

      lv |> form("#focus-form", %{"skill_id" => "#{@node}"}) |> render_change()
      refute has_element?(lv, ~s(button[disabled]), "Why does it matter?")

      lv |> element("button", "Why does it matter?") |> render_click()
      html = render_async(lv)
      assert html =~ "Why does Node.js matter for this goal?"
      assert html =~ "prerequisite for Next.js"

      lv |> element("button", "Other ways to learn it") |> render_click()
      assert render_async(lv) =~ "Ways to learn Node.js"
    end

    test "accepts a free-text question and clears the box", %{conn: conn, scope: scope} do
      Application.put_env(:skillpath_ai, :test_provider_response, {:ok, @good})
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")

      lv
      |> form("#question-form", question: %{text: "How long will this take?"})
      |> render_submit()

      html = render_async(lv)

      assert html =~ "How long will this take?"
      assert html =~ "Start with JavaScript."
    end

    test "escapes AI output instead of rendering it as HTML", %{conn: conn, scope: scope} do
      evil =
        Jason.encode!(%{
          answer: "<script>alert('x')</script><img src=x onerror=alert(1)>",
          next_skill: nil
        })

      Application.put_env(:skillpath_ai, :test_provider_response, {:ok, evil})
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")

      lv |> element("button", "Explain my gaps") |> render_click()
      html = render_async(lv)

      refute html =~ "<script>alert"
      refute html =~ "<img src=x"
      assert html =~ "&lt;script&gt;"
    end

    test "shows a friendly message when rate limited", %{conn: conn, scope: scope} do
      configure(ask_per_minute: 1)
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")

      lv |> element("button", "Explain my gaps") |> render_click()
      render_async(lv)
      lv |> element("button", "Explain my gaps") |> render_click()
      html = render_async(lv)

      assert html =~ "asking too quickly"
      assert length(Assistant.list_messages(scope, goal)) == 2
    end

    test "rejects forged focus events without a selected skill", %{conn: conn, scope: scope} do
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")

      render_hook(lv, "ask_focus", %{"kind" => "why_skill"})
      render_hook(lv, "ask", %{"kind" => "drop_table"})
      render_hook(lv, "focus", %{"skill_id" => "92; DROP"})

      assert Assistant.list_messages(scope, goal) == []
      assert has_element?(lv, "#assistant-empty")
    end

    test "a focus skill outside the report is refused by the server", %{conn: conn, scope: scope} do
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")

      render_hook(lv, "focus", %{"skill_id" => "92"})
      render_hook(lv, "ask_focus", %{"kind" => "why_skill"})
      assert render_async(lv) =~ "could not be answered"
      assert Assistant.list_messages(scope, goal) == []
    end

    test "clears the conversation", %{conn: conn, scope: scope} do
      goal = goal_with_next!(scope)
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")

      lv |> element("button", "Explain my gaps") |> render_click()
      render_async(lv)
      assert has_element?(lv, "#messages .chat")

      lv |> element("button", "Clear") |> render_click()
      assert has_element?(lv, "#assistant-empty")
      assert Assistant.list_messages(scope, goal) == []
    end

    test "restores earlier messages on reload", %{conn: conn, scope: scope} do
      goal = goal_with_next!(scope)
      {:ok, _} = Assistant.ask(scope, goal, %{kind: :next_skill})
      {:ok, lv, _html} = live(conn, ~p"/goals/#{goal.id}/assistant")

      assert has_element?(lv, "#messages", "What should I learn next?")
      refute has_element?(lv, "#assistant-empty")
    end

    test "is linked from the goal and roadmap pages", %{conn: conn, scope: scope} do
      goal = goal_with_next!(scope)

      for path <- [~p"/goals/#{goal.id}", ~p"/goals/#{goal.id}/roadmap"] do
        {:ok, lv, _} = live(conn, path)
        assert has_element?(lv, ~s(a[href="/goals/#{goal.id}/assistant"]))
      end
    end

    test "another user's goal looks like a missing goal", %{conn: conn} do
      theirs = goal_with_next!(user_scope_fixture())

      assert {:error, {:live_redirect, %{to: "/goals", flash: flash}}} =
               live(conn, ~p"/goals/#{theirs.id}/assistant")

      assert flash["error"] == "That goal could not be found."

      assert {:error, {:live_redirect, %{to: "/goals"}}} =
               live(conn, ~p"/goals/garbage/assistant")
    end
  end
end
