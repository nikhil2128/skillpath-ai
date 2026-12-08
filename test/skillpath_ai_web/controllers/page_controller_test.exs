defmodule SkillpathAiWeb.PageControllerTest do
  use SkillpathAiWeb.ConnCase

  test "GET / shows the landing page to anonymous visitors", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "Know your skills"
  end

  describe "when logged in" do
    setup :register_and_log_in_user

    test "GET / redirects to the dashboard", %{conn: conn} do
      conn = get(conn, ~p"/")
      assert redirected_to(conn) == ~p"/dashboard"
    end
  end
end
