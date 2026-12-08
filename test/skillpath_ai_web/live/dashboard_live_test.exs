defmodule SkillpathAiWeb.DashboardLiveTest do
  use SkillpathAiWeb.ConnCase

  import Phoenix.LiveViewTest

  test "redirects anonymous visitors to log in", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(conn, ~p"/dashboard")
  end

  describe "when logged in" do
    setup :register_and_log_in_user

    test "shows the empty state", %{conn: conn} do
      {:ok, lv, html} = live(conn, ~p"/dashboard")
      assert html =~ "Dashboard"
      assert has_element?(lv, "#dashboard-empty")
    end

    test "renders a single account menu", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/dashboard")
      assert length(Regex.scan(~r{href="/users/log-out"}, html)) == 1
    end
  end
end
