defmodule SkillpathAiWeb.GoalsLive do
  @moduledoc "Goals: list the user's goals, start one from a template, or create a custom goal."
  use SkillpathAiWeb, :live_view

  alias SkillpathAi.Goals
  alias SkillpathAi.Goals.{Goal, Templates}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        Goals
        <:subtitle>
          Choose what you are working towards. Each goal has its own requirements and roadmap.
        </:subtitle>
      </.header>

      <div :if={@goals == []} id="goals-empty" class="card border border-base-300 bg-base-100">
        <div class="card-body items-center text-center">
          <.icon name="hero-flag" class="size-10 text-primary" />
          <h2 class="card-title">No goals yet</h2>
          <p class="text-base-content/70">Start from a template below or create your own.</p>
        </div>
      </div>

      <ul :if={@goals != []} id="goals" class="space-y-3" aria-label="Your goals">
        <li
          :for={goal <- @goals}
          id={"goal-#{goal.id}"}
          class={["card border border-base-300 bg-base-100", goal.status == :archived && "opacity-60"]}
        >
          <div class="card-body flex-row items-center justify-between gap-4 p-4">
            <div class="min-w-0">
              <.link navigate={~p"/goals/#{goal.id}"} class="font-semibold hover:underline">
                {goal.title}
              </.link>
              <p class="text-sm text-base-content/60">
                {kind_label(goal.kind)} · {goal.skill_count} required {if goal.skill_count == 1,
                  do: "skill",
                  else: "skills"}
              </p>
            </div>
            <span :if={goal.status == :archived} class="badge badge-ghost">Archived</span>
          </div>
        </li>
      </ul>

      <section aria-labelledby="templates-title" class="space-y-3">
        <h2 id="templates-title" class="text-xl font-semibold">Start from a template</h2>
        <p class="text-sm text-base-content/70">
          Templates are starting points written by us. You can change every requirement afterwards.
        </p>
        <div class="grid gap-3 sm:grid-cols-2">
          <div
            :for={t <- @templates}
            id={"template-#{t.key}"}
            class="card border border-base-300 bg-base-100"
          >
            <div class="card-body p-4">
              <h3 class="card-title text-base">{t.title}</h3>
              <p class="text-sm text-base-content/70">{t.description}</p>
              <div class="card-actions mt-2 items-center justify-between">
                <span class="text-xs text-base-content/60">{length(t.skills)} skills</span>
                <button
                  type="button"
                  class="btn btn-primary btn-sm"
                  phx-click="use_template"
                  phx-value-key={t.key}
                  phx-disable-with="Creating..."
                >
                  Use template
                </button>
              </div>
            </div>
          </div>
        </div>
      </section>

      <section class="card border border-base-300 bg-base-100" aria-labelledby="custom-title">
        <div class="card-body">
          <h2 id="custom-title" class="card-title">Create a custom goal</h2>
          <.form for={@form} id="goal-form" phx-change="validate" phx-submit="create">
            <div class="grid gap-x-4 sm:grid-cols-3">
              <div class="sm:col-span-2">
                <.input field={@form[:title]} type="text" label="Title" maxlength="120" />
              </div>
              <div>
                <.input
                  field={@form[:kind]}
                  type="select"
                  label="Kind"
                  prompt="Choose a kind"
                  options={@kind_options}
                />
              </div>
              <div class="sm:col-span-3">
                <.input
                  field={@form[:description]}
                  type="textarea"
                  label="Description (optional)"
                  rows="2"
                />
              </div>
            </div>
            <.button variant="primary" phx-disable-with="Creating...">Create goal</.button>
          </.form>
        </div>
      </section>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:page_title, "Goals")
      |> assign(:templates, Templates.all())
      |> assign(:kind_options, for(k <- Goal.kinds(), do: {kind_label(k), k}))
      |> load_goals()
      |> assign_form()

    {:ok, socket}
  end

  @impl true
  def handle_event("validate", %{"goal" => params}, socket) do
    changeset =
      socket.assigns.current_scope
      |> Goals.change_goal(%Goal{}, params)
      |> Map.put(:action, :validate)

    {:noreply, assign(socket, :form, to_form(changeset))}
  end

  def handle_event("create", %{"goal" => params}, socket) do
    case Goals.create_goal(socket.assigns.current_scope, params) do
      {:ok, goal} ->
        {:noreply,
         socket |> put_flash(:info, "Goal created.") |> push_navigate(to: ~p"/goals/#{goal.id}")}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset))}
    end
  end

  def handle_event("use_template", %{"key" => key}, socket) do
    case Goals.create_goal_from_template(socket.assigns.current_scope, key) do
      {:ok, goal} ->
        {:noreply,
         socket
         |> put_flash(:info, "Created “#{goal.title}” from a template.")
         |> push_navigate(to: ~p"/goals/#{goal.id}")}

      {:error, :unknown_template} ->
        {:noreply, put_flash(socket, :error, "That template does not exist.")}

      {:error, _changeset} ->
        {:noreply,
         put_flash(socket, :error, "You have reached the limit of #{Goals.max_goals()} goals.")}
    end
  end

  defp load_goals(socket),
    do: assign(socket, :goals, Goals.list_goals(socket.assigns.current_scope))

  defp assign_form(socket) do
    changeset = Goals.change_goal(socket.assigns.current_scope, %Goal{})
    assign(socket, :form, to_form(changeset))
  end

  @doc false
  def kind_label(kind), do: kind |> Atom.to_string() |> String.capitalize()
end
