defmodule SkillpathAi.Assistant.TestProvider do
  @moduledoc """
  Stub provider for tests. Set `:test_provider_response` in the application env
  to `{:ok, text}`, `{:error, reason}` or a 2-arity function `(request, opts)`;
  set `:test_provider_notify` to a pid to receive `{:provider_called, request, opts}`.
  With nothing set it fails with `{:error, :network}`.
  """
  @behaviour SkillpathAi.Assistant.Provider

  @impl true
  def complete(request, opts) do
    case Application.get_env(:skillpath_ai, :test_provider_notify) do
      pid when is_pid(pid) -> send(pid, {:provider_called, request, opts})
      _ -> :ok
    end

    case Application.get_env(:skillpath_ai, :test_provider_response, {:error, :network}) do
      fun when is_function(fun, 2) -> fun.(request, opts)
      response -> response
    end
  end
end
