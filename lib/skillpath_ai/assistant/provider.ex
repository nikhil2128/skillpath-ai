defmodule SkillpathAi.Assistant.Provider do
  @moduledoc """
  Boundary to an AI provider. Adapters return raw text or a *generic* error
  reason; they must never include credentials, request bodies or response
  bodies in the error (callers log the reason).

  The provider and model are chosen by configuration (decision D5).
  """

  @type request :: %{system: String.t(), prompt: String.t()}
  @type reason ::
          :timeout
          | :network
          | :rate_limited
          | :unauthorized
          | :truncated
          | :invalid_response
          | {:http, integer()}

  @callback complete(request(), keyword()) :: {:ok, String.t()} | {:error, reason()}
end
