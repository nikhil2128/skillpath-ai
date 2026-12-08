defmodule SkillpathAiWeb.SecurityHeadersTest do
  use SkillpathAiWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  setup do
    on_exit(fn -> Application.delete_env(:skillpath_ai, SkillpathAiWeb.SecurityHeaders) end)
  end

  test "enforces a CSP whose nonce matches the inline script", %{conn: conn} do
    conn = get(conn, ~p"/users/log-in")
    [csp] = get_resp_header(conn, "content-security-policy")
    [_, nonce] = Regex.run(~r/script-src 'self' 'nonce-([\w-]+)'/, csp)

    assert csp =~ "object-src 'none'"
    assert csp =~ "frame-ancestors 'none'"
    refute csp =~ "unsafe-eval"
    assert html_response(conn, 200) =~ ~s(<script nonce="#{nonce}">)
  end

  test "nonce differs per request", %{conn: conn} do
    nonce = fn c -> c |> get(~p"/users/log-in") |> get_resp_header("content-security-policy") end
    refute nonce.(conn) == nonce.(build_conn())
  end

  test "report-only mode switches the header", %{conn: conn} do
    Application.put_env(:skillpath_ai, SkillpathAiWeb.SecurityHeaders, mode: :report_only)
    conn = get(conn, ~p"/users/log-in")
    refute Enum.any?(get_resp_header(conn, "content-security-policy"), &(&1 =~ "script-src"))
    assert [_] = get_resp_header(conn, "content-security-policy-report-only")
  end

  test "pages have a skip link and a main landmark", %{conn: conn} do
    {:ok, _lv, html} = live(conn, ~p"/users/log-in")
    assert html =~ ~s(href="#main-content")
    assert html =~ ~s(id="main-content")
  end
end
