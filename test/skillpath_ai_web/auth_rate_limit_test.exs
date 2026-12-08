defmodule SkillpathAiWeb.AuthRateLimitTest do
  use SkillpathAiWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import SkillpathAi.AccountsFixtures
  import Swoosh.TestAssertions

  alias SkillpathAi.Guard
  alias SkillpathAiWeb.{AuthRateLimit, ClientIp}

  @key SkillpathAiWeb.AuthRateLimit

  setup do
    Guard.reset()
    original = Application.get_env(:skillpath_ai, @key)
    original_proxy = Application.get_env(:skillpath_ai, :trust_proxy_headers)

    on_exit(fn ->
      Application.put_env(:skillpath_ai, @key, original)
      Application.put_env(:skillpath_ai, :trust_proxy_headers, original_proxy)
      Guard.reset()
    end)
  end

  # LiveViewTest builds connect_info from the conn unless this private key overrides it.
  defp flush_emails do
    receive do
      {:email, _} -> flush_emails()
    after
      0 -> :ok
    end
  end

  defp from_address(conn, address, x_headers \\ []) do
    info = %{peer_data: %{address: address, port: 1, ssl_cert: nil}, x_headers: x_headers}
    Plug.Conn.put_private(conn, :live_view_connect_info, info)
  end

  defp limits(policy, config), do: Application.put_env(:skillpath_ai, @key, [{policy, config}])

  describe "AuthRateLimit.check/2" do
    test "limits each identifier kind independently" do
      limits(:magic_link, ip: {2, 60}, email: {1, 60})

      assert :ok = AuthRateLimit.check(:magic_link, ip: "1.1.1.1", email: "a@x.com")
      # the email is exhausted, even from a different address
      assert {:error, {:rate_limited, _}} =
               AuthRateLimit.check(:magic_link, ip: "2.2.2.2", email: "a@x.com")

      # another email from the first address: still within the address limit
      assert :ok = AuthRateLimit.check(:magic_link, ip: "1.1.1.1", email: "b@x.com")

      assert {:error, {:rate_limited, _}} =
               AuthRateLimit.check(:magic_link, ip: "1.1.1.1", email: "c@x.com")
    end

    test "emails are compared case-insensitively and ignoring surrounding spaces" do
      limits(:magic_link, email: {1, 60})
      assert :ok = AuthRateLimit.check(:magic_link, email: "Person@Example.com")
      assert {:error, _} = AuthRateLimit.check(:magic_link, email: "  person@example.COM ")
    end

    test "policies do not share counters" do
      Application.put_env(:skillpath_ai, @key,
        magic_link: [email: {1, 60}],
        registration: [email: {1, 60}]
      )

      assert :ok = AuthRateLimit.check(:magic_link, email: "a@x.com")
      assert :ok = AuthRateLimit.check(:registration, email: "a@x.com")
    end

    test "skips unknown addresses and non-string identifiers instead of failing" do
      limits(:magic_link, ip: {1, 60}, email: {1, 60})

      for _ <- 1..3, do: assert(:ok = AuthRateLimit.check(:magic_link, ip: nil, email: nil))
      assert :ok = AuthRateLimit.check(:magic_link, email: ["a@x.com"])
      assert :ok = AuthRateLimit.check(:magic_link, email: %{"x" => 1})
    end

    test "a policy or kind without a configured limit is not limited" do
      limits(:magic_link, email: {1, 60})
      for _ <- 1..3, do: assert(:ok = AuthRateLimit.check(:registration, email: "a@x.com"))
      for _ <- 1..3, do: assert(:ok = AuthRateLimit.check(:magic_link, ip: "1.1.1.1"))
    end

    test "never keeps the raw email or address in memory" do
      limits(:magic_link, email: {5, 60}, ip: {5, 60})
      AuthRateLimit.check(:magic_link, email: "secret.person@example.com", ip: "203.0.113.7")

      dump = :ets.tab2list(Guard) |> inspect()
      refute dump =~ "secret.person"
      refute dump =~ "203.0.113.7"
    end

    test "message rounds up to whole minutes" do
      assert AuthRateLimit.message({:rate_limited, 1}) =~ "1 minute."
      assert AuthRateLimit.message({:rate_limited, 61}) =~ "2 minutes."
    end
  end

  describe "ClientIp.from_conn/1" do
    test "uses the peer address and ignores x-forwarded-for by default" do
      conn =
        %{build_conn() | remote_ip: {10, 0, 0, 9}} |> put_req_header("x-forwarded-for", "6.6.6.6")

      assert ClientIp.from_conn(conn) == "10.0.0.9"
    end

    test "behind a trusted proxy uses the last x-forwarded-for entry, not a spoofed first one" do
      Application.put_env(:skillpath_ai, :trust_proxy_headers, true)

      conn =
        %{build_conn() | remote_ip: {10, 0, 0, 1}}
        |> put_req_header("x-forwarded-for", "6.6.6.6, 198.51.100.4")

      assert ClientIp.from_conn(conn) == "198.51.100.4"
    end

    test "trusting the proxy but receiving no header falls back to the peer" do
      Application.put_env(:skillpath_ai, :trust_proxy_headers, true)
      assert ClientIp.from_conn(%{build_conn() | remote_ip: {10, 0, 0, 1}}) == "10.0.0.1"
    end
  end

  describe "ClientIp in LiveViews" do
    test "assigns the peer address, ignoring forwarded headers by default", %{conn: conn} do
      conn = from_address(conn, {203, 0, 113, 9}, [{"x-forwarded-for", "6.6.6.6"}])
      {:ok, lv, _html} = live(conn, ~p"/users/log-in")
      assert :sys.get_state(lv.pid).socket.assigns.client_ip == "203.0.113.9"
    end

    test "uses the last forwarded entry when the proxy is trusted", %{conn: conn} do
      Application.put_env(:skillpath_ai, :trust_proxy_headers, true)
      conn = from_address(conn, {10, 0, 0, 1}, [{"x-forwarded-for", "6.6.6.6, 198.51.100.4"}])
      {:ok, lv, _html} = live(conn, ~p"/users/log-in")
      assert :sys.get_state(lv.pid).socket.assigns.client_ip == "198.51.100.4"
    end
  end

  describe "password login" do
    test "blocks further attempts for an email, even with the right password", %{conn: conn} do
      user = user_fixture() |> set_password()
      limits(:password_login, email: {3, 300})

      for _ <- 1..3 do
        conn =
          post(conn, ~p"/users/log-in", %{
            "user" => %{"email" => user.email, "password" => "wrong password!"}
          })

        assert Phoenix.Flash.get(conn.assigns.flash, :error) == "Invalid email or password"
      end

      conn =
        post(conn, ~p"/users/log-in", %{
          "user" => %{"email" => user.email, "password" => valid_user_password()}
        })

      assert redirected_to(conn) == ~p"/users/log-in"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "Too many attempts"
      refute get_session(conn, :user_token)
    end

    test "limits by address across different emails", %{conn: conn} do
      limits(:password_login, ip: {2, 300})

      attempt = fn email ->
        post(conn, ~p"/users/log-in", %{
          "user" => %{"email" => email, "password" => "wrong password!"}
        })
      end

      for n <- 1..2,
          do:
            assert(
              Phoenix.Flash.get(attempt.("u#{n}@example.com").assigns.flash, :error) ==
                "Invalid email or password"
            )

      assert Phoenix.Flash.get(attempt.("u3@example.com").assigns.flash, :error) =~
               "Too many attempts"
    end

    test "other emails are unaffected by one email's limit", %{conn: conn} do
      user = user_fixture() |> set_password()
      limits(:password_login, email: {1, 300})

      post(conn, ~p"/users/log-in", %{
        "user" => %{"email" => "victim@example.com", "password" => "x" |> String.duplicate(12)}
      })

      conn =
        post(conn, ~p"/users/log-in", %{
          "user" => %{"email" => user.email, "password" => valid_user_password()}
        })

      assert redirected_to(conn) == SkillpathAiWeb.UserAuth.signed_in_path(conn)
    end

    test "the limit message does not reveal whether the account exists", %{conn: conn} do
      user = user_fixture() |> set_password()
      limits(:password_login, email: {1, 300})
      body = fn email -> %{"user" => %{"email" => email, "password" => "wrong password!"}} end

      for email <- [user.email, "ghost@example.com"] do
        post(conn, ~p"/users/log-in", body.(email))
        blocked = post(conn, ~p"/users/log-in", body.(email))
        assert Phoenix.Flash.get(blocked.assigns.flash, :error) =~ "Too many attempts"
      end
    end

    test "malformed parameters do not crash the limiter", %{conn: conn} do
      limits(:password_login, email: {1, 300})

      assert_raise FunctionClauseError, fn ->
        post(conn, ~p"/users/log-in", %{"user" => %{"email" => ["a"], "password" => "x"}})
      end
    end
  end

  describe "magic link requests" do
    test "stop sending email after the limit, identically for known and unknown emails", %{
      conn: conn
    } do
      user = user_fixture()
      flush_emails()
      limits(:magic_link, email: {2, 600})

      for email <- [user.email, "ghost@example.com"] do
        for _ <- 1..2 do
          {:ok, lv, _html} = live(conn, ~p"/users/log-in")
          lv |> form("#login_form_magic", user: %{email: email}) |> render_submit()
          {path, _flash} = assert_redirect(lv)
          assert path == ~p"/users/log-in"
        end

        {:ok, lv, _html} = live(conn, ~p"/users/log-in")
        html = lv |> form("#login_form_magic", user: %{email: email}) |> render_submit()
        assert html =~ "Too many attempts"
      end

      # Only the first two requests for the real account sent mail.
      for _ <- 1..2, do: assert_email_sent(to: user.email)
      refute_email_sent()
    end

    test "are limited per address too", %{conn: conn} do
      limits(:magic_link, ip: {1, 600})

      conn =
        from_address(conn, {203, 0, 113, 5})

      {:ok, lv, _} = live(conn, ~p"/users/log-in")
      lv |> form("#login_form_magic", user: %{email: "a@example.com"}) |> render_submit()
      assert_redirect(lv)

      {:ok, lv, _} = live(conn, ~p"/users/log-in")

      assert lv |> form("#login_form_magic", user: %{email: "b@example.com"}) |> render_submit() =~
               "Too many attempts"
    end
  end

  describe "registration" do
    test "limits sign-ups per email and sends no further mail", %{conn: conn} do
      limits(:registration, email: {1, 3600})
      email = unique_user_email()

      {:ok, lv, _} = live(conn, ~p"/users/register")
      lv |> form("#registration_form", user: %{email: email}) |> render_submit()
      assert_redirect(lv)
      assert_email_sent(to: email)

      {:ok, lv, _} = live(conn, ~p"/users/register")

      assert lv |> form("#registration_form", user: %{email: email}) |> render_submit() =~
               "Too many attempts"

      refute_email_sent()
    end

    test "limits sign-ups per address", %{conn: conn} do
      limits(:registration, ip: {1, 3600})

      conn =
        from_address(conn, {203, 0, 113, 6})

      {:ok, lv, _} = live(conn, ~p"/users/register")
      lv |> form("#registration_form", user: %{email: unique_user_email()}) |> render_submit()
      assert_redirect(lv)

      {:ok, lv, _} = live(conn, ~p"/users/register")

      assert lv
             |> form("#registration_form", user: %{email: unique_user_email()})
             |> render_submit() =~ "Too many attempts"
    end

    test "validation errors still show normally within the limit", %{conn: conn} do
      {:ok, lv, _} = live(conn, ~p"/users/register")

      assert lv |> form("#registration_form", user: %{email: "not an email"}) |> render_submit() =~
               "must have the @ sign"
    end
  end

  describe "email change" do
    setup :register_and_log_in_user

    test "is limited per user", %{conn: conn} do
      limits(:email_change, user_id: {1, 3600})
      {:ok, lv, _} = live(conn, ~p"/users/settings")

      lv |> form("#email_form", user: %{email: unique_user_email()}) |> render_submit()
      assert render(lv) =~ "A link to confirm your email change has been sent"

      assert lv |> form("#email_form", user: %{email: unique_user_email()}) |> render_submit() =~
               "Too many attempts"
    end
  end
end
