defmodule SkillpathAiWeb.SkillsLive do
  @moduledoc "My Skills: add, edit and remove the skills in the user's profile."
  use SkillpathAiWeb, :live_view

  alias SkillpathAi.Analysis.Graph
  alias SkillpathAi.Profiles
  alias SkillpathAi.Profiles.UserSkill
  alias SkillpathAi.Skills

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        My Skills
        <:subtitle>
          Rate your current proficiency. Your goals are compared against these levels.
        </:subtitle>
      </.header>

      <section class="card border border-base-300 bg-base-100" aria-labelledby="form-title">
        <div class="card-body">
          <h2 id="form-title" class="card-title">
            {if @editing, do: "Edit #{@editing.skill.name}", else: "Add a skill"}
          </h2>

          <.form for={@form} id="user-skill-form" phx-change="validate" phx-submit="save">
            <div class="grid gap-x-4 sm:grid-cols-3">
              <div :if={is_nil(@editing)} class="sm:col-span-2">
                <.input
                  field={@form[:skill_id]}
                  type="select"
                  label="Skill"
                  prompt="Choose a skill"
                  searchable
                  options={@skill_options}
                />
              </div>
              <div class={if @editing, do: "sm:col-span-2", else: ""}>
                <.input
                  field={@form[:level]}
                  type="select"
                  label="Proficiency"
                  prompt="Choose a level"
                  options={@level_options}
                />
              </div>
              <div>
                <.input
                  field={@form[:years_experience]}
                  type="number"
                  label="Years of experience"
                  min="0"
                  max="60"
                  step="0.5"
                />
              </div>
              <div class="sm:col-span-3">
                <.input field={@form[:notes]} type="textarea" label="Notes (optional)" rows="2" />
              </div>
            </div>
            <div class="flex gap-2">
              <.button variant="primary" phx-disable-with="Saving...">
                {if @editing, do: "Save changes", else: "Add skill"}
              </.button>
              <button :if={@editing} type="button" class="btn btn-ghost" phx-click="cancel_edit">
                Cancel
              </button>
            </div>
          </.form>
        </div>
      </section>

      <div :if={@user_skills == []} id="skills-empty" class="card border border-base-300 bg-base-100">
        <div class="card-body items-center text-center">
          <.icon name="hero-academic-cap" class="size-10 text-primary" />
          <h2 class="card-title">No skills yet</h2>
          <p class="text-base-content/70">Add the first skill above to start your profile.</p>
        </div>
      </div>

      <ul :if={@user_skills != []} id="user-skills" class="space-y-3" aria-label="Your skills">
        <li
          :for={us <- @user_skills}
          id={"user-skill-#{us.id}"}
          class="card border border-base-300 bg-base-100"
        >
          <div class="card-body flex-row items-center justify-between gap-4 p-4">
            <div class="min-w-0">
              <p class="font-semibold">{us.skill.name}</p>
              <p class="truncate text-sm text-base-content/60">{@paths[us.skill_id]}</p>
              <p :if={us.years_experience} class="text-sm text-base-content/70">
                {format_years(us.years_experience)}
              </p>
              <p :if={us.notes} class="mt-1 whitespace-pre-line text-sm">{us.notes}</p>
            </div>
            <div class="flex shrink-0 items-center gap-2">
              <span class={["badge", level_badge(us.level)]}>
                {us.level} · {UserSkill.level_label(us.level)}
              </span>
              <button
                type="button"
                class="btn btn-ghost btn-sm"
                phx-click="edit"
                phx-value-id={us.id}
                aria-label={"Edit #{us.skill.name}"}
              >
                <.icon name="hero-pencil-square" class="size-4" />
              </button>
              <button
                type="button"
                class="btn btn-ghost btn-sm text-error"
                phx-click="delete"
                phx-value-id={us.id}
                data-confirm={"Remove #{us.skill.name} from your profile?"}
                aria-label={"Remove #{us.skill.name}"}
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
  def mount(_params, _session, socket) do
    graph = Skills.graph()

    skills =
      for skill <- Graph.skills(graph) do
        {skill.id, Enum.join(Graph.path(graph, skill.id), " › ")}
      end

    socket =
      socket
      |> assign(:page_title, "My Skills")
      |> assign(:all_skills, Enum.sort_by(skills, &elem(&1, 1)))
      |> assign(:paths, Map.new(skills))
      |> assign(
        :level_options,
        for({level, label} <- UserSkill.levels(), do: {"#{level} · #{label}", level})
      )
      |> load_profile()
      |> start_new()

    {:ok, socket}
  end

  @impl true
  def handle_event("validate", %{"user_skill" => params}, socket) do
    {:noreply, assign(socket, :form, to_form(changeset(socket, params, validate: true)))}
  end

  def handle_event("save", %{"user_skill" => params}, %{assigns: %{editing: nil}} = socket) do
    case Profiles.create_user_skill(socket.assigns.current_scope, params) do
      {:ok, user_skill} ->
        {:noreply,
         socket
         |> put_flash(:info, "Added #{socket.assigns.paths[user_skill.skill_id]}.")
         |> load_profile()
         |> start_new()}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset))}
    end
  end

  def handle_event("save", %{"user_skill" => params}, %{assigns: %{editing: editing}} = socket) do
    case Profiles.update_user_skill(socket.assigns.current_scope, editing, params) do
      {:ok, _user_skill} ->
        {:noreply, socket |> put_flash(:info, "Skill updated.") |> load_profile() |> start_new()}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset))}
    end
  end

  def handle_event("edit", %{"id" => id}, socket) do
    case Profiles.get_user_skill(socket.assigns.current_scope, id) do
      nil ->
        {:noreply, put_flash(socket, :error, "That skill could not be found.")}

      user_skill ->
        scope = socket.assigns.current_scope
        form = scope |> Profiles.change_user_skill(user_skill) |> to_form()
        {:noreply, assign(socket, editing: user_skill, form: form)}
    end
  end

  def handle_event("cancel_edit", _params, socket), do: {:noreply, start_new(socket)}

  def handle_event("delete", %{"id" => id}, socket) do
    scope = socket.assigns.current_scope

    case Profiles.get_user_skill(scope, id) do
      nil ->
        {:noreply, put_flash(socket, :error, "That skill could not be found.")}

      user_skill ->
        {:ok, _} = Profiles.delete_user_skill(scope, user_skill)

        {:noreply,
         socket
         |> put_flash(:info, "Removed #{user_skill.skill.name}.")
         |> load_profile()
         |> start_new()}
    end
  end

  defp changeset(%{assigns: %{editing: nil, current_scope: scope}}, params, validate: true) do
    scope
    |> Profiles.change_user_skill(%UserSkill{user_id: scope.user.id}, params, :create)
    |> Map.put(:action, :validate)
  end

  defp changeset(%{assigns: %{editing: editing, current_scope: scope}}, params, validate: true) do
    scope
    |> Profiles.change_user_skill(editing, params, :update)
    |> Map.put(:action, :validate)
  end

  defp start_new(socket) do
    scope = socket.assigns.current_scope

    changeset =
      Profiles.change_user_skill(scope, %UserSkill{user_id: scope.user.id}, %{}, :create)

    assign(socket, editing: nil, form: to_form(changeset))
  end

  defp load_profile(socket) do
    user_skills = Profiles.list_user_skills(socket.assigns.current_scope)
    rated = MapSet.new(user_skills, & &1.skill_id)

    socket
    |> assign(:user_skills, user_skills)
    |> assign(
      :skill_options,
      for({id, label} <- socket.assigns.all_skills, id not in rated, do: {label, id})
    )
  end

  defp format_years(years) when years == 1, do: "1 year of experience"
  defp format_years(years), do: "#{format_number(years)} years of experience"

  defp format_number(n) when n == trunc(n), do: Integer.to_string(trunc(n))
  defp format_number(n), do: Float.to_string(n)

  defp level_badge(0), do: "badge-ghost"
  defp level_badge(1), do: "badge-info"
  defp level_badge(2), do: "badge-primary"
  defp level_badge(3), do: "badge-secondary"
  defp level_badge(4), do: "badge-accent"
end
