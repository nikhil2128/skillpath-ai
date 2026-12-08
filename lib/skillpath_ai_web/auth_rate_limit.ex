defmodule SkillpathAiWeb.AuthRateLimit do
  @moduledoc """
  Rate limits for the sensitive authentication actions (AGENTS.md §5).

  Each policy limits by client address and by identifier (a hash of the email,
  or the user id). Limits apply to the *attempt*, never to whether the account
  exists, so they cannot be used to enumerate users. Limits are configurable
  under this module's key as `policy: [ip: {limit, window_seconds}, ...]`.
  State is per node (see `SkillpathAi.Guard`).
  """

  alias SkillpathAi.Guard

  @type policy :: :password_login | :magic_link | :registration | :email_change
  @type result :: :ok | {:error, {:rate_limited, pos_integer()}}

  @doc """
  Counts one attempt for `policy`. `identifiers` may contain `ip:` (string or nil),
  `email:` (string) and `user_id:`; each present identifier is checked against
  the policy's matching limit, and the first one exceeded wins.
  """
  @spec check(policy(), keyword()) :: result()
  def check(policy, identifiers) do
    limits = Keyword.get(config(), policy, [])

    Enum.reduce_while(identifiers, :ok, fn {kind, value}, :ok ->
      case {Keyword.get(limits, kind), value} do
        {nil, _value} ->
          {:cont, :ok}

        {_limit, value} when not is_binary(value) ->
          {:cont, :ok}

        {{limit, window}, value} ->
          case Guard.hit({:auth, policy, kind}, digest(value), limit, window) do
            :ok -> {:cont, :ok}
            {:error, _} = error -> {:halt, error}
          end
      end
    end)
  end

  @doc "Friendly message for a limited attempt."
  @spec message({:rate_limited, pos_integer()}) :: String.t()
  def message({:rate_limited, seconds}) do
    minutes = div(seconds + 59, 60)

    "Too many attempts. Please try again in #{minutes} #{if minutes == 1, do: "minute", else: "minutes"}."
  end

  defp digest(value) when is_binary(value) do
    :crypto.hash(:sha256, String.downcase(String.trim(value))) |> binary_part(0, 12)
  end

  defp config, do: Application.get_env(:skillpath_ai, __MODULE__, [])
end
