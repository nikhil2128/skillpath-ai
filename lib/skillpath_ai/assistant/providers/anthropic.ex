defmodule SkillpathAi.Assistant.Providers.Anthropic do
  @moduledoc """
  Anthropic Messages API adapter built on `Req`.

  Applies explicit connect and receive timeouts and a bounded number of
  retries (429, 5xx and timeouts only). Errors are reduced to generic atoms so
  neither the API key nor any response body can leak into logs or the UI.
  """
  @behaviour SkillpathAi.Assistant.Provider

  @default_base_url "https://api.anthropic.com"
  @api_version "2023-06-01"

  @impl true
  def complete(%{system: system, prompt: prompt}, opts) do
    case Keyword.get(opts, :api_key) do
      key when is_binary(key) and key != "" -> request(system, prompt, key, opts)
      _ -> {:error, :unauthorized}
    end
  end

  defp request(system, prompt, api_key, opts) do
    body = %{
      model: Keyword.fetch!(opts, :model),
      max_tokens: Keyword.fetch!(opts, :max_tokens),
      system: system,
      messages: [%{role: "user", content: prompt}]
    }

    req =
      Req.new(
        base_url: Keyword.get(opts, :base_url, @default_base_url),
        url: "/v1/messages",
        method: :post,
        headers: [{"x-api-key", api_key}, {"anthropic-version", @api_version}],
        json: body,
        connect_options: [timeout: Keyword.fetch!(opts, :connect_timeout)],
        receive_timeout: Keyword.fetch!(opts, :receive_timeout),
        retry: &retry?/2,
        max_retries: Keyword.fetch!(opts, :max_retries),
        retry_delay: Keyword.get(opts, :retry_delay, &backoff/1)
      )
      |> Req.merge(Keyword.get(opts, :req_options, []))

    req |> Req.request() |> interpret()
  end

  defp interpret({:ok, %Req.Response{status: 200, body: %{"content" => content} = body}})
       when is_list(content) do
    text = for %{"type" => "text", "text" => text} <- content, into: "", do: text

    cond do
      body["stop_reason"] == "max_tokens" -> {:error, :truncated}
      text == "" -> {:error, :invalid_response}
      true -> {:ok, text}
    end
  end

  defp interpret({:ok, %Req.Response{status: 200}}), do: {:error, :invalid_response}
  defp interpret({:ok, %Req.Response{status: 429}}), do: {:error, :rate_limited}

  defp interpret({:ok, %Req.Response{status: status}}) when status in [401, 403],
    do: {:error, :unauthorized}

  defp interpret({:ok, %Req.Response{status: status}}), do: {:error, {:http, status}}
  defp interpret({:error, %{reason: :timeout}}), do: {:error, :timeout}
  defp interpret({:error, _other}), do: {:error, :network}

  # Retry only what is likely transient.
  defp retry?(_request, %Req.Response{status: status}),
    do: status in [408, 429, 500, 502, 503, 504]

  defp retry?(_request, %{reason: reason}), do: reason in [:timeout, :econnrefused, :closed]
  defp retry?(_request, _other), do: false

  defp backoff(attempt), do: Integer.pow(2, attempt) * 500
end
