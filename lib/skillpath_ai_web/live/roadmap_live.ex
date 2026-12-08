defmodule SkillpathAiWeb.RoadmapLive do
  @moduledoc """
  The learning roadmap of one goal: ordered steps, progress and the next
  recommended step. Completing a step never edits the profile; the user is
  asked first (decision D3).
  """
  use SkillpathAiWeb, :live_view

  alias SkillpathAi.Analysis.{Graph, Resources}
  alias SkillpathAi.Goals
  alias SkillpathAi.Learning
  alias SkillpathAi.Profiles
  alias SkillpathAi.Profiles.UserSkill
  alias SkillpathAi.Skills

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.link navigate={~p"/goals/#{@goal.id}"} class="link text-sm">
        <.icon name="hero-arrow-left" class="size-4" /> Back to goal
      </.link>

      <.header>
        Learning roadmap
        <:subtitle>{@goal.title}</:subtitle>
        <:actions>
          <.link navigate={~p"/goals/#{@goal.id}/gap"} class="btn btn-ghost btn-sm">Gap analysis</.link>
          <.link navigate={~p"/goals/#{@goal.id}/assistant"} class="btn btn-ghost btn-sm">Ask the assistant</.link>
          <.link navigate={~p"/goals/#{@goal.id}"} class="btn btn-ghost btn-sm">Edit requirements</.link>
        </:actions>
      </.header>

      <div
        :if={@prompt}
        id="profile-prompt"
        role="alert"
        class="alert alert-info alert-vertical sm:alert-horizontal"
      >
        <.icon name="hero-light-bulb" class="size-6" />
        <span>
          Nice work on <strong>{@prompt.name}</strong>. Update My Skills to <strong>{level_text(@prompt.level)}</strong>?
          Your profile only changes if you say yes.
        </span>
        <div class="flex gap-2">
          <button type="button" class="btn btn-sm btn-primary" phx-click="update_profile">
            Update my skill
          </button>
          <button type="button" class="btn btn-sm btn-ghost" phx-click="dismiss_prompt">Not now</button>
        </div>
      </div>

      <div
        :if={@steps == [] && @archived == [] && @requirement_count == 0}
        id="roadmap-no-requirements"
        class="card border border-base-300 bg-base-100"
      >
        <div class="card-body items-center text-center">
          <.icon name="hero-clipboard-document-list" class="size-10 text-primary" />
          <h2 class="card-title">This goal has no required skills</h2>
          <p class="text-base-content/70">Add requirements and your roadmap will appear here.</p>
          <.link navigate={~p"/goals/#{@goal.id}"} class="btn btn-primary btn-sm">Add requirements</.link>
        </div>
      </div>

      <div
        :if={@steps == [] && @requirement_count > 0}
        id="roadmap-nothing-to-learn"
        role="status"
        class="alert alert-success"
      >
        <.icon name="hero-check-circle" class="size-6" />
        <span>You already meet every requirement of this goal. Nothing left to learn.</span>
      </div>

      <section
        :if={@steps != []}
        id="roadmap-progress"
        aria-label="Progress"
        class="stats stats-vertical w-full border border-base-300 bg-base-100 sm:stats-horizontal"
      >
        <div class="stat">
          <div class="stat-title">Progress</div>
          <div class="stat-value text-primary">{@progress.percent}%</div>
          <div class="stat-desc whitespace-normal">
            <progress
              class="progress progress-primary mb-1 block w-full"
              value={@progress.completed}
              max={@progress.total}
              aria-label="Roadmap progress"
            />
            {@progress.completed} of {@progress.total} steps completed
          </div>
        </div>
        <div class="stat">
          <div class="stat-title">Remaining effort</div>
          <div class="stat-value">~{@progress.remaining_hours} h</div>
          <div class="stat-desc whitespace-normal">Estimate only, not based on your pace</div>
        </div>
      </section>

      <section
        :if={@next}
        id="next-step"
        aria-labelledby="next-title"
        class="card border-2 border-primary bg-base-100"
      >
        <div class="card-body p-4">
          <h2 id="next-title" class="text-sm font-semibold uppercase tracking-wide text-primary">
            Next recommended step
          </h2>
          <p class="text-lg font-semibold">{@next.skill.name}</p>
          <p class="text-sm text-base-content/70">
            {level_text(@next.from_level)} → {level_text(@next.target_level)}
          </p>
        </div>
      </section>

      <p
        :if={@steps != [] && is_nil(@next)}
        id="roadmap-complete"
        role="status"
        class="alert alert-success"
      >
        <.icon name="hero-trophy" class="size-6" />
        Every step is completed. Update My Skills to close the gaps.
      </p>

      <ol :if={@steps != []} id="roadmap-steps" class="space-y-3" aria-label="Roadmap steps">
        <li
          :for={step <- @steps}
          id={"step-#{step.id}"}
          class={[
            "card border bg-base-100",
            @next && @next.id == step.id && "border-primary",
            !(@next && @next.id == step.id) && "border-base-300"
          ]}
        >
          <div class="card-body gap-2 p-4">
            <div class="flex flex-wrap items-start justify-between gap-2">
              <div class="min-w-0">
                <p class={["font-semibold", step.status == :completed && "line-through opacity-60"]}>
                  {step.position}. {step.skill.name}
                </p>
                <p class="truncate text-sm text-base-content/60">{@paths[step.skill_id]}</p>
              </div>
              <div class="flex items-center gap-2">
                <span class={[
                  "badge",
                  step.kind == :required && "badge-primary",
                  step.kind == :prerequisite && "badge-outline"
                ]}>
                  {if step.kind == :required, do: "Required", else: "Prerequisite"}
                </span>
                <span :if={step.status == :completed} class="badge badge-success">Completed</span>
                <button
                  :if={step.status == :pending}
                  type="button"
                  class="btn btn-sm btn-primary"
                  phx-click="complete"
                  phx-value-id={step.id}
                  aria-label={"Mark #{step.skill.name} as completed"}
                >
                  <.icon name="hero-check" class="size-4" /> Mark completed
                </button>
                <button
                  :if={step.status == :completed}
                  type="button"
                  class="btn btn-sm btn-ghost"
                  phx-click="reopen"
                  phx-value-id={step.id}
                  aria-label={"Mark #{step.skill.name} as not completed"}
                >
                  Undo
                </button>
              </div>
            </div>

            <p class="text-sm">
              Raise from <span class="font-medium">{level_text(step.from_level)}</span>
              to <span class="font-medium">{level_text(step.target_level)}</span>
              · <span class="text-base-content/70">~{step.effort_hours} h (estimate)</span>
            </p>
            <p :if={step.reason} class="text-sm">
              <span class="font-medium">Why:</span> {step.reason}
            </p>
            <p :if={step.needed_by != []} class="text-sm">
              <span class="font-medium">Why:</span>
              prerequisite for {Enum.map_join(step.needed_by, ", ", &@names[&1])}
            </p>
            <p :if={@prerequisites[step.skill_id] != []} class="text-sm text-base-content/70">
              <span class="font-medium">Builds on:</span>
              {Enum.join(@prerequisites[step.skill_id], " › ")}
            </p>
            <p class="flex flex-wrap items-center gap-x-4 gap-y-1 text-sm">
              <span class="font-medium">Resources:</span>
              <a
                :for={link <- resource_links(step.skill.name)}
                href={link.url}
                target="_blank"
                rel="noopener noreferrer"
                class="link"
              >
                {link.label}<span class="sr-only"> for {step.skill.name} (opens in a new tab)</span>
              </a>
            </p>
            <p :if={step.completed_level && step.status == :pending} class="text-xs text-warning">
              Target raised since you completed this at {level_text(step.completed_level)}.
            </p>
          </div>
        </li>
      </ol>

      <section :if={@archived != []} aria-labelledby="archived-title" class="space-y-2">
        <h2 id="archived-title" class="text-xl font-semibold">Completed earlier</h2>
        <p class="text-sm text-base-content/70">
          These steps are no longer part of this roadmap (the gap was closed or the requirement removed).
        </p>
        <ul id="roadmap-archived" class="space-y-2">
          <li
            :for={step <- @archived}
            id={"step-#{step.id}"}
            class="flex items-center justify-between rounded-box border border-base-300 bg-base-100 px-4 py-2"
          >
            <span><.icon name="hero-check-circle" class="size-5 text-success" /> {step.skill.name}</span>
            <span class="text-sm text-base-content/70">completed at {level_text(step.completed_level)}</span>
          </li>
        </ul>
      </section>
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
        skills = Graph.skills(graph)

        socket =
          socket
          |> assign(:page_title, "Roadmap · #{goal.title}")
          |> assign(:goal, goal)
          |> assign(:prompt, nil)
          |> assign(:names, Map.new(skills, &{&1.id, &1.name}))
          |> assign(:paths, Map.new(skills, &{&1.id, Enum.join(Graph.path(graph, &1.id), " › ")}))
          |> assign(:prerequisites, Map.new(skills, &{&1.id, ancestor_names(graph, &1.id)}))
          |> load_roadmap()

        {:ok, socket}
    end
  end

  @impl true
  def handle_event("complete", %{"id" => id}, socket) do
    scope = socket.assigns.current_scope

    case Learning.complete_step(scope, id) do
      {:ok, step} ->
        socket = socket |> load_roadmap() |> maybe_prompt(step)
        {:noreply, socket}

      {:error, :not_found} ->
        {:noreply, put_flash(socket, :error, "That step could not be found.")}
    end
  end

  def handle_event("reopen", %{"id" => id}, socket) do
    case Learning.reopen_step(socket.assigns.current_scope, id) do
      {:ok, _step} ->
        {:noreply, socket |> assign(:prompt, nil) |> load_roadmap()}

      {:error, :not_found} ->
        {:noreply, put_flash(socket, :error, "That step could not be found.")}
    end
  end

  # The prompt lives in server state only; the client never supplies skill or level.
  def handle_event("update_profile", _params, %{assigns: %{prompt: %{} = prompt}} = socket) do
    case Profiles.raise_level(socket.assigns.current_scope, prompt.skill_id, prompt.level) do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(:prompt, nil)
         |> put_flash(
           :info,
           "Updated My Skills: #{prompt.name} is now #{level_text(prompt.level)}."
         )
         |> load_roadmap()}

      {:error, _changeset} ->
        {:noreply,
         socket |> assign(:prompt, nil) |> put_flash(:error, "Could not update your skill.")}
    end
  end

  def handle_event("update_profile", _params, socket), do: {:noreply, socket}

  def handle_event("dismiss_prompt", _params, socket),
    do: {:noreply, assign(socket, :prompt, nil)}

  defp load_roadmap(socket) do
    %{current_scope: scope, goal: goal} = socket.assigns
    {:ok, roadmap} = Learning.sync_roadmap(scope, goal)
    {steps, archived} = Learning.list_steps(scope, roadmap)

    socket
    |> assign(:steps, steps)
    |> assign(:archived, archived)
    |> assign(:progress, Learning.progress(steps))
    |> assign(:next, Learning.next_step(steps))
    |> assign(:requirement_count, scope |> Goals.requirements(goal) |> map_size())
  end

  defp maybe_prompt(socket, step) do
    current = Map.get(Profiles.levels_by_skill(socket.assigns.current_scope), step.skill_id, 0)

    if current < step.target_level do
      assign(socket, :prompt, %{
        skill_id: step.skill_id,
        name: step.skill.name,
        level: step.target_level
      })
    else
      socket
    end
  end

  defp ancestor_names(graph, id) do
    graph
    |> Graph.ancestors(id)
    |> Enum.reverse()
    |> Enum.map(&elem(Graph.fetch(graph, &1), 1).name)
  end

  defp resource_links(name), do: Resources.links(name)

  defp level_text(level), do: "#{level} · #{UserSkill.level_label(level)}"
end
