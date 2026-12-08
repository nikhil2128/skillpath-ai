defmodule SkillpathAi.Assistant do
  @moduledoc """
  The context-aware learning assistant.

  The deterministic analysis engine stays authoritative: the assistant only
  *explains* what the engine computed. AI output is validated before use, can
  never mutate any data, and any failure (disabled, rate limited, breaker open,
  timeout, error, malformed or invalid answer) falls back to deterministic
  guidance (decision D13). Every function takes the `%Scope{}` first and only
  reaches data through the user's own goals.
  """

  import Ecto.Query, warn: false

  require Logger

  alias SkillpathAi.Accounts.Scope
  alias SkillpathAi.Assistant.{Context, Conversation, Fallback, Message, Prompt, Response}
  alias SkillpathAi.Guard
  alias SkillpathAi.Goals.Goal
  alias SkillpathAi.Repo

  @max_text 500
  @message_limit 200
  @page 50
  @kinds [:explain_gaps, :next_skill, :why_skill, :alternatives, :free_text]

  @type question :: %{
          required(:kind) => atom(),
          optional(:skill_id) => integer() | nil,
          optional(:text) => String.t() | nil
        }
  @type error :: :invalid_question | {:rate_limited, pos_integer()}

  @doc "Maximum length of a free-text question."
  def max_text, do: @max_text

  @doc "True when an AI provider is configured (an API key is present)."
  @spec ai_enabled?() :: boolean()
  def ai_enabled? do
    config = config()
    is_atom(config[:provider]) and config[:provider] != nil and config[:api_key] not in [nil, ""]
  end

  @doc "The latest messages of the goal's conversation, oldest first (at most #{@page})."
  @spec list_messages(Scope.t(), Goal.t()) :: [Message.t()]
  def list_messages(%Scope{user: user} = scope, %Goal{} = goal) do
    true = owned?(scope, goal)

    from(m in Message,
      join: c in assoc(m, :conversation),
      where: c.goal_id == ^goal.id and m.user_id == ^user.id,
      order_by: [desc: m.inserted_at, desc: m.id],
      limit: @page
    )
    |> Repo.all()
    |> Enum.reverse()
  end

  @doc "Deletes the goal's conversation history."
  @spec clear_conversation(Scope.t(), Goal.t()) :: :ok
  def clear_conversation(%Scope{user: user} = scope, %Goal{} = goal) do
    true = owned?(scope, goal)

    Repo.delete_all(
      from c in Conversation, where: c.goal_id == ^goal.id and c.user_id == ^user.id
    )

    :ok
  end

  @doc """
  Answers a question about one of the user's goals.

  `question` is `%{kind: kind, skill_id: id | nil, text: String.t() | nil}` with
  kind one of #{inspect(@kinds)}. `:why_skill` and `:alternatives` need a
  `skill_id` that appears in the goal's gap report; `:free_text` needs `text`.
  Returns the stored assistant message (`source` is `:ai` or `:fallback`).
  """
  @spec ask(Scope.t(), Goal.t(), question(), keyword()) :: {:ok, Message.t()} | {:error, error()}
  def ask(%Scope{user: user} = scope, %Goal{} = goal, question, opts \\ []) do
    true = owned?(scope, goal)

    with {:ok, question} <- normalize(question),
         :ok <- hard_limit(user.id, opts) do
      conversation = get_or_create_conversation(scope, goal)
      history = list_messages(scope, goal)

      case Context.build(scope, goal, focus_skill_id: question.skill_id, history: history) do
        {:ok, context} ->
          insert_message(conversation, user, :user, display_text(question, context), nil)
          {text, source} = generate(context, question, user.id, opts)
          message = insert_message(conversation, user, :assistant, text, source)
          trim(conversation)
          {:ok, message}

        {:error, :unknown_skill} ->
          {:error, :invalid_question}
      end
    end
  end

  ## Question handling

  defp normalize(%{kind: kind} = question) when kind in @kinds do
    skill_id = Map.get(question, :skill_id)
    text = question |> Map.get(:text) |> trim_text()

    cond do
      kind in [:why_skill, :alternatives] and not is_integer(skill_id) ->
        {:error, :invalid_question}

      kind == :free_text and (text == "" or String.length(text) > @max_text) ->
        {:error, :invalid_question}

      true ->
        {:ok,
         %{kind: kind, skill_id: skill_id, text: if(kind == :free_text, do: text, else: nil)}}
    end
  end

  defp normalize(_other), do: {:error, :invalid_question}

  defp trim_text(text) when is_binary(text), do: String.trim(text)
  defp trim_text(_other), do: ""

  # What the user "said", stored as their message.
  defp display_text(%{kind: :free_text, text: text}, _context), do: text
  defp display_text(%{kind: :explain_gaps}, _context), do: "Explain my skill gaps."
  defp display_text(%{kind: :next_skill}, _context), do: "What should I learn next?"

  defp display_text(%{kind: :why_skill}, %{focus: focus}),
    do: "Why does #{focus.skill} matter for this goal?"

  defp display_text(%{kind: :alternatives}, %{focus: focus}),
    do: "What are other ways to learn #{focus.skill}?"

  ## Generation: AI first when allowed, deterministic fallback otherwise

  defp generate(context, question, user_id, opts) do
    fallback = fn -> {Fallback.answer(question.kind, context), :fallback} end

    if use_ai?(user_id, opts) do
      case call_provider(context, question, opts) do
        {:ok, answer} -> {answer, :ai}
        :error -> fallback.()
      end
    else
      fallback.()
    end
  end

  defp use_ai?(user_id, opts) do
    config = config()

    ai_enabled?() and not Guard.breaker_open?(opts) and
      Guard.hit(:ai_minute, user_id, config[:ai_per_minute], 60, opts) == :ok and
      Guard.hit(:ai_day, user_id, config[:ai_per_day], 86_400, opts) == :ok
  end

  defp call_provider(context, question, opts) do
    config = config()
    request = Prompt.request(context, question)

    case safe_complete(config[:provider], request, provider_opts(config)) do
      {:ok, raw} ->
        # The provider answered, so it is healthy even if the content is unusable.
        Guard.record_success()

        case Response.parse(raw, context) do
          {:ok, %{answer: answer}} ->
            {:ok, answer}

          {:error, reason} ->
            Logger.warning("assistant: discarded invalid provider response: #{inspect(reason)}")
            :error
        end

      {:error, reason} ->
        Logger.warning("assistant: provider call failed: #{inspect(reason)}")
        Guard.record_failure(config[:breaker_threshold], config[:breaker_cooldown_seconds], opts)
        :error
    end
  end

  # A misbehaving adapter must not take the question down with it. Only a
  # generic reason is kept: exception messages could contain secrets.
  defp safe_complete(provider, request, opts) do
    provider.complete(request, opts)
  rescue
    _exception -> {:error, :crashed}
  catch
    _kind, _value -> {:error, :crashed}
  end

  defp provider_opts(config) do
    Keyword.take(config, [
      :api_key,
      :model,
      :max_tokens,
      :connect_timeout,
      :receive_timeout,
      :max_retries,
      :base_url,
      :req_options,
      :retry_delay
    ])
  end

  ## Persistence

  defp hard_limit(user_id, opts) do
    case Guard.hit(:ask, user_id, config()[:ask_per_minute], 60, opts) do
      :ok -> :ok
      {:error, {:rate_limited, _seconds}} = error -> error
    end
  end

  defp get_or_create_conversation(%Scope{user: user}, goal) do
    Repo.insert!(%Conversation{user_id: user.id, goal_id: goal.id},
      on_conflict: :nothing,
      conflict_target: :goal_id
    )

    Repo.one!(from c in Conversation, where: c.goal_id == ^goal.id and c.user_id == ^user.id)
  end

  defp insert_message(conversation, user, role, content, source) do
    Repo.insert!(%Message{
      conversation_id: conversation.id,
      user_id: user.id,
      role: role,
      content: content,
      source: source
    })
  end

  # Keep only the newest messages so a conversation cannot grow without bound.
  defp trim(conversation) do
    keep =
      from m in Message,
        where: m.conversation_id == ^conversation.id,
        order_by: [desc: m.inserted_at, desc: m.id],
        limit: @message_limit,
        select: m.id

    Repo.delete_all(
      from m in Message,
        where: m.conversation_id == ^conversation.id and m.id not in subquery(keep)
    )
  end

  defp owned?(%Scope{user: user}, %Goal{user_id: user_id}), do: user.id == user_id

  defp config, do: Application.get_env(:skillpath_ai, __MODULE__, [])
end
