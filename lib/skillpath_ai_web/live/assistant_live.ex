defmodule SkillpathAiWeb.AssistantLive do
  @moduledoc """
  AI learning assistant for one goal. The assistant only explains what the
  deterministic engine computed; the provider call runs asynchronously and any
  failure falls back to deterministic guidance.
  """
  use SkillpathAiWeb, :live_view

  alias SkillpathAi.Assistant
  alias SkillpathAi.Goals
  alias SkillpathAi.Learning

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.link navigate={~p"/goals/#{@goal.id}"} class="link text-sm">
        <.icon name="hero-arrow-left" class="size-4" /> Back to goal
      </.link>

      <.header>
        Learning assistant
        <:subtitle>{@goal.title}</:subtitle>
        <:actions>
          <.link navigate={~p"/goals/#{@goal.id}/roadmap"} class="btn btn-ghost btn-sm">Roadmap</.link>
          <button
            :if={@messages != []}
            type="button"
            class="btn btn-ghost btn-sm text-error"
            phx-click="clear"
            data-confirm="Delete this conversation?"
          >
            Clear
          </button>
        </:actions>
      </.header>

      <div
        id="assistant-mode"
        class={["alert", @ai_enabled && "alert-info", !@ai_enabled && "alert-warning"]}
        role="note"
      >
        <.icon name="hero-information-circle" class="size-6" />
        <span :if={@ai_enabled}>
          Answers may come from an AI model and are advisory. Your skill levels, gaps and learning order
          are always computed from the skill dependency graph, never by the AI.
        </span>
        <span :if={!@ai_enabled}>
          The AI service is not configured, so you get deterministic guidance built from your gap analysis and roadmap.
        </span>
      </div>

      <section aria-labelledby="quick-title" class="card border border-base-300 bg-base-100">
        <div class="card-body gap-3">
          <h2 id="quick-title" class="card-title">Ask</h2>
          <div class="flex flex-wrap gap-2">
            <button
              type="button"
              class="btn btn-sm btn-primary"
              phx-click="ask"
              phx-value-kind="explain_gaps"
              disabled={@pending}
            >
              Explain my gaps
            </button>
            <button
              type="button"
              class="btn btn-sm btn-primary"
              phx-click="ask"
              phx-value-kind="next_skill"
              disabled={@pending}
            >
              What should I learn next?
            </button>
          </div>

          <form id="focus-form" phx-change="focus" class="flex flex-wrap items-end gap-2">
            <div class="min-w-48 flex-1">
              <label for="focus_skill_id" class="label text-sm">About a specific skill</label>
              <.select_search select_id="focus_skill_id" label="Skill" />
              <select
                id="focus_skill_id"
                name="skill_id"
                class="select w-full"
                phx-hook="SearchableSelect"
              >
                <option value="">Choose a skill</option>
                <option
                  :for={{label, id} <- @skill_options}
                  value={id}
                  selected={@focus_skill_id == id}
                >
                  {label}
                </option>
              </select>
            </div>
            <button
              type="button"
              class="btn btn-sm"
              phx-click="ask_focus"
              phx-value-kind="why_skill"
              disabled={@pending || is_nil(@focus_skill_id)}
            >
              Why does it matter?
            </button>
            <button
              type="button"
              class="btn btn-sm"
              phx-click="ask_focus"
              phx-value-kind="alternatives"
              disabled={@pending || is_nil(@focus_skill_id)}
            >
              Other ways to learn it
            </button>
          </form>

          <.form for={@form} id="question-form" phx-submit="ask_text">
            <.input
              field={@form[:text]}
              type="textarea"
              label="Or ask your own question"
              rows="2"
              maxlength={Assistant.max_text()}
              placeholder="e.g. How should I split my time between these skills?"
            />
            <.button variant="primary" phx-disable-with="Asking..." disabled={@pending}>Ask</.button>
          </.form>
        </div>
      </section>

      <div
        :if={@messages == [] && !@pending}
        id="assistant-empty"
        class="card border border-base-300 bg-base-100"
      >
        <div class="card-body items-center text-center">
          <.icon name="hero-chat-bubble-left-right" class="size-10 text-primary" />
          <h2 class="card-title">No questions yet</h2>
          <p class="text-base-content/70">
            Ask about your gaps, what to learn next, or why a skill matters.
          </p>
        </div>
      </div>

      <div id="messages" class="space-y-2" aria-live="polite">
        <div
          :for={message <- @messages}
          id={"message-#{message.id}"}
          class={[
            "chat",
            message.role == :user && "chat-end",
            message.role == :assistant && "chat-start"
          ]}
        >
          <div :if={message.role == :assistant} class="chat-header text-xs text-base-content/60">
            {if message.source == :ai, do: "AI assistant", else: "Offline guidance"}
          </div>
          <div class={[
            "chat-bubble whitespace-pre-line",
            message.role == :user && "chat-bubble-primary"
          ]}>
            {message.content}
          </div>
        </div>
        <div :if={@pending} id="assistant-thinking" role="status" class="chat chat-start">
          <div class="chat-bubble">
            <span class="loading loading-dots loading-sm"></span> Thinking…
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    scope = socket.assigns.current_scope

    case Goals.get_goal(scope, id) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "That goal could not be found.")
         |> push_navigate(to: ~p"/goals")}

      goal ->
        {:ok, report} = Learning.gap_report(scope, goal)

        socket =
          socket
          |> assign(:page_title, "Assistant · #{goal.title}")
          |> assign(:goal, goal)
          |> assign(:ai_enabled, Assistant.ai_enabled?())
          |> assign(:skill_options, for(item <- report.items, do: {item.name, item.skill_id}))
          |> assign(:focus_skill_id, nil)
          |> assign(:pending, false)
          |> assign(:form, to_form(%{"text" => ""}, as: :question))
          |> assign(:messages, Assistant.list_messages(scope, goal))

        {:ok, socket}
    end
  end

  @impl true
  def handle_event("focus", %{"skill_id" => skill_id}, socket) do
    focus =
      case Integer.parse(skill_id) do
        {id, ""} -> id
        _ -> nil
      end

    {:noreply, assign(socket, :focus_skill_id, focus)}
  end

  def handle_event("ask", %{"kind" => kind}, socket) when kind in ~w(explain_gaps next_skill) do
    {:noreply, start_question(socket, %{kind: String.to_existing_atom(kind)})}
  end

  def handle_event(
        "ask_focus",
        %{"kind" => kind},
        %{assigns: %{focus_skill_id: skill_id}} = socket
      )
      when kind in ~w(why_skill alternatives) and is_integer(skill_id) do
    {:noreply, start_question(socket, %{kind: String.to_existing_atom(kind), skill_id: skill_id})}
  end

  def handle_event("ask_text", %{"question" => %{"text" => text}}, socket) do
    {:noreply, start_question(socket, %{kind: :free_text, text: text})}
  end

  def handle_event("clear", _params, socket) do
    :ok = Assistant.clear_conversation(socket.assigns.current_scope, socket.assigns.goal)
    {:noreply, assign(socket, :messages, [])}
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def handle_async(:ask, {:ok, {:ok, _message}}, socket) do
    messages = Assistant.list_messages(socket.assigns.current_scope, socket.assigns.goal)

    {:noreply,
     socket
     |> assign(:pending, false)
     |> assign(:messages, messages)
     |> assign(:form, to_form(%{"text" => ""}, as: :question))}
  end

  def handle_async(:ask, {:ok, {:error, {:rate_limited, seconds}}}, socket) do
    {:noreply,
     socket
     |> assign(:pending, false)
     |> put_flash(:error, "You are asking too quickly. Try again in #{seconds} seconds.")}
  end

  def handle_async(:ask, {:ok, {:error, _reason}}, socket) do
    {:noreply,
     socket
     |> assign(:pending, false)
     |> put_flash(:error, "That question could not be answered.")}
  end

  # The task crashed or was killed: show a generic message, never the internals.
  def handle_async(:ask, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> assign(:pending, false)
     |> put_flash(:error, "Something went wrong. Please try again.")}
  end

  defp start_question(%{assigns: %{pending: true}} = socket, _question), do: socket

  defp start_question(socket, question) do
    scope = socket.assigns.current_scope
    goal = socket.assigns.goal

    socket
    |> assign(:pending, true)
    |> start_async(:ask, fn -> Assistant.ask(scope, goal, question) end)
  end
end
