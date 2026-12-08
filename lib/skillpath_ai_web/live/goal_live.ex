defmodule SkillpathAiWeb.GoalLive do
  @moduledoc "A single goal: edit its details and manage the skills it requires."
  use SkillpathAiWeb, :live_view

  alias SkillpathAi.Analysis.Graph
  alias SkillpathAi.Goals
  alias SkillpathAi.Goals.GoalSkill
  alias SkillpathAi.Profiles.UserSkill
  alias SkillpathAi.Skills

  import SkillpathAiWeb.GoalsLive, only: [kind_label: 1]

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.link navigate={~p"/goals"} class="link text-sm">
        <.icon name="hero-arrow-left" class="size-4" /> All goals
      </.link>

      <.header>
        {@goal.title}
        <:subtitle>
          {kind_label(@goal.kind)}
          <span :if={@goal.status == :archived} class="badge badge-ghost ml-2">Archived</span>
        </:subtitle>
        <:actions>
          <.link navigate={~p"/goals/#{@goal.id}/gap"} class="btn btn-ghost btn-sm">
            Gap analysis
          </.link>
          <.link navigate={~p"/goals/#{@goal.id}/roadmap"} class="btn btn-primary btn-sm">
            Roadmap
          </.link>
          <.link navigate={~p"/goals/#{@goal.id}/assistant"} class="btn btn-ghost btn-sm">
            Assistant
          </.link>
          <button
            :if={@goal.status == :active}
            type="button"
            class="btn btn-ghost btn-sm"
            phx-click="archive"
          >
            Archive
          </button>
          <button
            :if={@goal.status == :archived}
            type="button"
            class="btn btn-ghost btn-sm"
            phx-click="restore"
          >
            Restore
          </button>
          <button
            type="button"
            class="btn btn-ghost btn-sm text-error"
            phx-click="delete_goal"
            data-confirm="Delete this goal and its requirements? This cannot be undone."
          >
            Delete
          </button>
        </:actions>
      </.header>

      <section class="card border border-base-300 bg-base-100" aria-labelledby="details-title">
        <div class="card-body">
          <h2 id="details-title" class="card-title">Details</h2>
          <.form
            for={@goal_form}
            id="goal-details-form"
            phx-change="validate_goal"
            phx-submit="save_goal"
          >
            <div class="grid gap-x-4 sm:grid-cols-3">
              <div class="sm:col-span-2">
                <.input field={@goal_form[:title]} type="text" label="Title" maxlength="120" />
              </div>
              <div>
                <.input field={@goal_form[:kind]} type="select" label="Kind" options={@kind_options} />
              </div>
              <div class="sm:col-span-3">
                <.input field={@goal_form[:description]} type="textarea" label="Description" rows="2" />
              </div>
            </div>
            <.button phx-disable-with="Saving...">Save details</.button>
          </.form>
        </div>
      </section>

      <section class="card border border-base-300 bg-base-100" aria-labelledby="req-form-title">
        <div class="card-body">
          <h2 id="req-form-title" class="card-title">
            {if @editing, do: "Edit #{@editing.skill.name}", else: "Add a required skill"}
          </h2>
          <.form for={@req_form} id="requirement-form" phx-change="validate_req" phx-submit="save_req">
            <div class="grid gap-x-4 sm:grid-cols-3">
              <div :if={is_nil(@editing)} class="sm:col-span-2">
                <.input
                  field={@req_form[:skill_id]}
                  type="select"
                  label="Skill"
                  prompt="Choose a skill"
                  searchable
                  options={@skill_options}
                />
              </div>
              <div class={if @editing, do: "sm:col-span-3", else: ""}>
                <.input
                  field={@req_form[:required_level]}
                  type="select"
                  label="Required proficiency"
                  prompt="Choose a level"
                  options={@level_options}
                />
              </div>
              <div class="sm:col-span-3">
                <.input
                  field={@req_form[:reason]}
                  type="textarea"
                  label="Why is it required? (optional)"
                  rows="2"
                />
              </div>
            </div>
            <div class="flex gap-2">
              <.button variant="primary" phx-disable-with="Saving...">
                {if @editing, do: "Save changes", else: "Add requirement"}
              </.button>
              <button :if={@editing} type="button" class="btn btn-ghost" phx-click="cancel_edit">
                Cancel
              </button>
            </div>
          </.form>
        </div>
      </section>

      <div
        :if={@requirements == []}
        id="requirements-empty"
        class="card border border-base-300 bg-base-100"
      >
        <div class="card-body items-center text-center">
          <.icon name="hero-clipboard-document-list" class="size-10 text-primary" />
          <h2 class="card-title">No required skills yet</h2>
          <p class="text-base-content/70">Add the skills this goal needs, and the level for each.</p>
        </div>
      </div>

      <ul :if={@requirements != []} id="requirements" class="space-y-3" aria-label="Required skills">
        <li
          :for={gs <- @requirements}
          id={"requirement-#{gs.id}"}
          class="card border border-base-300 bg-base-100"
        >
          <div class="card-body flex-row items-center justify-between gap-4 p-4">
            <div class="min-w-0">
              <p class="font-semibold">{gs.skill.name}</p>
              <p class="truncate text-sm text-base-content/60">{@paths[gs.skill_id]}</p>
              <p class="mt-1 text-sm">{gs.reason || "No reason given."}</p>
            </div>
            <div class="flex shrink-0 items-center gap-2">
              <span class="badge badge-primary">
                {gs.required_level} · {UserSkill.level_label(gs.required_level)}
              </span>
              <button
                type="button"
                class="btn btn-ghost btn-sm"
                phx-click="edit_req"
                phx-value-id={gs.id}
                aria-label={"Edit #{gs.skill.name}"}
              >
                <.icon name="hero-pencil-square" class="size-4" />
              </button>
              <button
                type="button"
                class="btn btn-ghost btn-sm text-error"
                phx-click="remove_req"
                phx-value-id={gs.id}
                data-confirm={"Remove #{gs.skill.name} from this goal?"}
                aria-label={"Remove #{gs.skill.name}"}
              >
                <.icon name="hero-trash" class="size-4" />
              </button>
            </div>
          </div>
        </li>
      </ul>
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
        graph = Skills.graph()

        skills =
          for skill <- Graph.skills(graph),
              do: {skill.id, Enum.join(Graph.path(graph, skill.id), " › ")}

        socket =
          socket
          |> assign(:page_title, goal.title)
          |> assign(:goal, goal)
          |> assign(
            :kind_options,
            for(k <- SkillpathAi.Goals.Goal.kinds(), do: {kind_label(k), k})
          )
          |> assign(:all_skills, Enum.sort_by(skills, &elem(&1, 1)))
          |> assign(:paths, Map.new(skills))
          |> assign(
            :level_options,
            for(
              {level, label} <- UserSkill.levels(),
              level > 0,
              do: {"#{level} · #{label}", level}
            )
          )
          |> assign_goal_form()
          |> load_requirements()
          |> start_new_req()

        {:ok, socket}
    end
  end

  @impl true
  def handle_event("validate_goal", %{"goal" => params}, socket) do
    changeset =
      socket.assigns.current_scope
      |> Goals.change_goal(socket.assigns.goal, params)
      |> Map.put(:action, :validate)

    {:noreply, assign(socket, :goal_form, to_form(changeset))}
  end

  def handle_event("save_goal", %{"goal" => params}, socket) do
    case Goals.update_goal(socket.assigns.current_scope, socket.assigns.goal, params) do
      {:ok, goal} ->
        {:noreply,
         socket
         |> assign(goal: goal, page_title: goal.title)
         |> assign_goal_form()
         |> put_flash(:info, "Goal updated.")}

      {:error, changeset} ->
        {:noreply, assign(socket, :goal_form, to_form(changeset))}
    end
  end

  def handle_event("archive", _params, socket),
    do: set_status(socket, :archived, "Goal archived.")

  def handle_event("restore", _params, socket), do: set_status(socket, :active, "Goal restored.")

  def handle_event("delete_goal", _params, socket) do
    {:ok, _} = Goals.delete_goal(socket.assigns.current_scope, socket.assigns.goal)

    {:noreply, socket |> put_flash(:info, "Goal deleted.") |> push_navigate(to: ~p"/goals")}
  end

  def handle_event("validate_req", %{"goal_skill" => params}, socket) do
    {:noreply, assign(socket, :req_form, to_form(req_changeset(socket, params)))}
  end

  def handle_event("save_req", %{"goal_skill" => params}, %{assigns: %{editing: nil}} = socket) do
    %{current_scope: scope, goal: goal} = socket.assigns

    case Goals.add_goal_skill(scope, goal, params) do
      {:ok, gs} ->
        {:noreply,
         socket
         |> put_flash(:info, "Added #{socket.assigns.paths[gs.skill_id]}.")
         |> load_requirements()
         |> start_new_req()}

      {:error, changeset} ->
        {:noreply, assign(socket, :req_form, to_form(changeset))}
    end
  end

  def handle_event(
        "save_req",
        %{"goal_skill" => params},
        %{assigns: %{editing: editing}} = socket
      ) do
    %{current_scope: scope, goal: goal} = socket.assigns

    case Goals.update_goal_skill(scope, goal, editing, params) do
      {:ok, _gs} ->
        {:noreply,
         socket
         |> put_flash(:info, "Requirement updated.")
         |> load_requirements()
         |> start_new_req()}

      {:error, changeset} ->
        {:noreply, assign(socket, :req_form, to_form(changeset))}
    end
  end

  def handle_event("edit_req", %{"id" => id}, socket) do
    %{current_scope: scope, goal: goal} = socket.assigns

    case Goals.get_goal_skill(scope, goal, id) do
      nil ->
        {:noreply, put_flash(socket, :error, "That requirement could not be found.")}

      gs ->
        form = scope |> Goals.change_goal_skill(goal, gs) |> to_form()
        {:noreply, assign(socket, editing: gs, req_form: form)}
    end
  end

  def handle_event("cancel_edit", _params, socket), do: {:noreply, start_new_req(socket)}

  def handle_event("remove_req", %{"id" => id}, socket) do
    %{current_scope: scope, goal: goal} = socket.assigns

    case Goals.get_goal_skill(scope, goal, id) do
      nil ->
        {:noreply, put_flash(socket, :error, "That requirement could not be found.")}

      gs ->
        {:ok, _} = Goals.remove_goal_skill(scope, goal, gs)

        {:noreply,
         socket
         |> put_flash(:info, "Removed #{gs.skill.name}.")
         |> load_requirements()
         |> start_new_req()}
    end
  end

  defp set_status(socket, status, message) do
    {:ok, goal} = Goals.set_goal_status(socket.assigns.current_scope, socket.assigns.goal, status)
    {:noreply, socket |> assign(:goal, goal) |> put_flash(:info, message)}
  end

  defp req_changeset(%{assigns: %{editing: nil} = assigns}, params) do
    assigns.current_scope
    |> Goals.change_goal_skill(
      assigns.goal,
      %GoalSkill{goal_id: assigns.goal.id},
      params,
      :create
    )
    |> Map.put(:action, :validate)
  end

  defp req_changeset(%{assigns: %{editing: editing} = assigns}, params) do
    assigns.current_scope
    |> Goals.change_goal_skill(assigns.goal, editing, params, :update)
    |> Map.put(:action, :validate)
  end

  defp assign_goal_form(socket) do
    changeset = Goals.change_goal(socket.assigns.current_scope, socket.assigns.goal)
    assign(socket, :goal_form, to_form(changeset))
  end

  defp start_new_req(socket) do
    %{current_scope: scope, goal: goal} = socket.assigns

    changeset =
      Goals.change_goal_skill(scope, goal, %GoalSkill{goal_id: goal.id}, %{}, :create)

    assign(socket, editing: nil, req_form: to_form(changeset))
  end

  defp load_requirements(socket) do
    %{current_scope: scope, goal: goal} = socket.assigns
    requirements = Goals.list_goal_skills(scope, goal)
    required = MapSet.new(requirements, & &1.skill_id)

    socket
    |> assign(:requirements, requirements)
    |> assign(
      :skill_options,
      for({id, label} <- socket.assigns.all_skills, id not in required, do: {label, id})
    )
  end
end
