defmodule SkillpathAiWeb.ClientIp do
  @moduledoc """
  Determines the client address used as a rate-limit key.

  By default only the TCP peer address is trusted. Behind a reverse proxy
  every request would then share the proxy's address, so deployments behind
  exactly one trusted proxy set `trust_proxy_headers: true`
  (env `TRUST_PROXY_HEADERS=true`): the **last** `x-forwarded-for` entry is
  used, which is the address that proxy itself observed. Never enable this
  without a proxy that overwrites or appends the header, or clients could
  spoof their address and dodge the limits.
  """

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [connected?: 1, get_connect_info: 2]

  @doc "Client address of a `Plug.Conn` as a string."
  @spec from_conn(Plug.Conn.t()) :: String.t()
  def from_conn(%Plug.Conn{} = conn) do
    conn
    |> Plug.Conn.get_req_header("x-forwarded-for")
    |> resolve(conn.remote_ip)
  end

  @doc "LiveView `on_mount` hook: assigns `:client_ip` (nil on the static render)."
  def on_mount(:assign, _params, _session, socket) do
    ip =
      if connected?(socket) do
        peer = get_connect_info(socket, :peer_data)
        forwarded = get_connect_info(socket, :x_headers) |> forwarded_values()
        resolve(forwarded, peer && peer.address)
      end

    {:cont, assign(socket, :client_ip, ip)}
  end

  defp forwarded_values(nil), do: []

  defp forwarded_values(headers) do
    for {name, value} <- headers, String.downcase(name) == "x-forwarded-for", do: value
  end

  defp resolve(forwarded, peer_address) do
    case {trust_proxy?(), last_forwarded(forwarded)} do
      {true, ip} when is_binary(ip) -> ip
      _ -> format(peer_address)
    end
  end

  defp last_forwarded([]), do: nil

  defp last_forwarded(values) do
    values
    |> Enum.join(",")
    |> String.split(",")
    |> List.last()
    |> String.trim()
    |> case do
      "" -> nil
      ip -> String.slice(ip, 0, 64)
    end
  end

  defp format(nil), do: nil
  defp format(address) when is_tuple(address), do: address |> :inet.ntoa() |> to_string()

  defp trust_proxy?, do: Application.get_env(:skillpath_ai, :trust_proxy_headers, false)
end
