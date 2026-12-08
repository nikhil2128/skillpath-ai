defmodule SkillpathAiWeb.SecurityHeaders do
  @moduledoc """
  Adds a Content-Security-Policy with a per-request script nonce.

  The nonce is exposed as `@csp_nonce` for the root layout's inline theme script.
  Mode comes from `config :skillpath_ai, SkillpathAiWeb.SecurityHeaders, mode: ...`:

    * `:enforce` – send `content-security-policy` (default, production)
    * `:report_only` – send `content-security-policy-report-only`
    * `:off` – send nothing (development, where the live reloader injects inline code)
  """
  @behaviour Plug

  import Plug.Conn

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    nonce = 18 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
    conn = assign(conn, :csp_nonce, nonce)

    case mode() do
      :off -> conn
      :report_only -> put_resp_header(conn, "content-security-policy-report-only", policy(nonce))
      _enforce -> put_resp_header(conn, "content-security-policy", policy(nonce))
    end
  end

  @doc false
  def policy(nonce) do
    Enum.join(
      [
        "default-src 'self'",
        "script-src 'self' 'nonce-#{nonce}'",
        # LiveView and DaisyUI set inline style attributes.
        "style-src 'self' 'unsafe-inline'",
        "img-src 'self' data:",
        "font-src 'self'",
        "connect-src 'self'",
        "object-src 'none'",
        "base-uri 'self'",
        "form-action 'self'",
        "frame-ancestors 'none'"
      ],
      "; "
    )
  end

  defp mode do
    :skillpath_ai |> Application.get_env(__MODULE__, []) |> Keyword.get(:mode, :enforce)
  end
end
