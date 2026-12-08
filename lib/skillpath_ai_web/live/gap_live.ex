defmodule SkillpathAiWeb.GapLive do
  @moduledoc "Skill gap analysis for one goal: what is missing, why, and in what order to learn it."
  use SkillpathAiWeb, :live_view

  alias SkillpathAi.Analysis.{Gap, Graph}
  alias SkillpathAi.Goals
  alias SkillpathAi.Learning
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
        Skill gap analysis
        <:subtitle>{@goal.title}</:subtitle>
        <:actions>
          <.link navigate={~p"/goals/#{@goal.id}/roadmap"} class="btn btn-primary btn-sm">
            View roadmap
          </.link>
          <.link navigate={~p"/goals/#{@goal.id}"} class="btn btn-ghost btn-sm">
            Edit requirements
          </.link>
          <.link navigate={~p"/skills"} class="btn btn-ghost btn-sm">Update my skills</.link>
        </:actions>
      </.header>

      <div
        :if={@report.summary.required == 0}
        id="gap-no-requirements"
        class="card border border-base-300 bg-base-100"
      >
        <div class="card-body items-center text-center">
          <.icon name="hero-clipboard-document-list" class="size-10 text-primary" />
          <h2 class="card-title">This goal has no required skills</h2>
          <p class="text-base-content/70">Add requirements to see how you compare.</p>
          <.link navigate={~p"/goals/#{@goal.id}"} class="btn btn-primary btn-sm">
            Add requirements
          </.link>
        </div>
      </div>

      <div :if={@report.summary.required > 0} class="space-y-6">
        <section
          aria-label="Summary"
          id="gap-summary"
          class="stats stats-vertical w-full border border-base-300 bg-base-100 sm:stats-horizontal"
        >
          <div class="stat">
            <div class="stat-title">Requirements met</div>
            <div class="stat-value text-primary">
              {@report.summary.satisfied}/{@report.summary.required}
            </div>
            <div class="stat-desc whitespace-normal">
              <progress
                class="progress progress-primary w-full"
                value={@report.summary.satisfied}
                max={@report.summary.required}
                aria-label="Requirements met"
              />
            </div>
          </div>
          <div class="stat">
            <div class="stat-title">Skills to learn</div>
            <div class="stat-value">{@report.summary.gaps}</div>
            <div class="stat-desc whitespace-normal">
              incl. {@report.summary.prerequisite_gaps} prerequisite{if @report.summary.prerequisite_gaps ==
                                                                          1,
                                                                        do: "",
                                                                        else: "s"}
            </div>
          </div>
          <div class="stat">
            <div class="stat-title">Total level gap</div>
            <div class="stat-value">{@report.summary.total_gap_levels}</div>
            <div class="stat-desc whitespace-normal">proficiency levels to gain</div>
          </div>
        </section>

        <div :if={@open == []} id="gap-complete" role="status" class="alert alert-success">
          <.icon name="hero-check-circle" class="size-6" />
          <span>You meet every requirement of this goal.</span>
        </div>

        <section :if={@open != []} aria-labelledby="open-title" class="space-y-3">
          <h2 id="open-title" class="text-xl font-semibold">To learn, in order</h2>
          <ol id="gap-open" class="space-y-3">
            <li
              :for={{item, index} <- Enum.with_index(@open, 1)}
              id={"gap-item-#{item.skill_id}"}
              class="card border border-base-300 bg-base-100"
            >
              <div class="card-body gap-2 p-4">
                <div class="flex flex-wrap items-center justify-between gap-2">
                  <div class="min-w-0">
                    <p class="font-semibold">{index}. {item.name}</p>
                    <p class="truncate text-sm text-base-content/60">{@paths[item.skill_id]}</p>
                  </div>
                  <div class="flex items-center gap-2">
                    <span class={[
                      "badge",
                      item.kind == :required && "badge-primary",
                      item.kind == :prerequisite && "badge-outline"
                    ]}>
                      {if item.kind == :required, do: "Required", else: "Prerequisite"}
                    </span>
                    <span class={[
                      "badge",
                      item.status == :missing && "badge-error",
                      item.status == :insufficient && "badge-warning"
                    ]}>
                      {if item.status == :missing, do: "Missing", else: "Needs improvement"}
                    </span>
                  </div>
                </div>
                <p class="text-sm">
                  <span class="font-medium">{level_text(item.current_level)}</span>
                  <.icon name="hero-arrow-right" class="size-4" />
                  <span class="font-medium">{level_text(item.required_level)}</span>
                  <span class="text-base-content/60">
                    (gap of {item.gap} {if item.gap == 1, do: "level", else: "levels"})
                  </span>
                </p>
                <p :if={item.reason} class="text-sm text-base-content/80">
                  <span class="font-medium">Why:</span> {item.reason}
                </p>
                <p :if={item.needed_by != []} class="text-sm text-base-content/80">
                  <span class="font-medium">Prerequisite for:</span>
                  {Enum.map_join(item.needed_by, ", ", &@names[&1])}
                </p>
              </div>
            </li>
          </ol>
        </section>

        <section :if={@met != []} aria-labelledby="met-title" class="space-y-3">
          <h2 id="met-title" class="text-xl font-semibold">Already met</h2>
          <ul id="gap-met" class="space-y-2">
            <li
              :for={item <- @met}
              id={"gap-item-#{item.skill_id}"}
              class="flex items-center justify-between rounded-box border border-base-300 bg-base-100 px-4 py-2"
            >
              <span>
                <.icon name="hero-check-circle" class="size-5 text-success" /> {item.name}
                <span :if={item.kind == :prerequisite} class="text-xs text-base-content/60">
                  (prerequisite)
                </span>
              </span>
              <span class="text-sm text-base-content/70">
                {level_text(item.current_level)} · needs {item.required_level}
              </span>
            </li>
          </ul>
        </section>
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
        graph = Skills.graph()

        socket =
          socket
          |> assign(:page_title, "Gap analysis · #{goal.title}")
          |> assign(:goal, goal)
          |> assign(:report, report)
          |> assign(:open, Gap.gaps(report))
          |> assign(:met, Enum.filter(report.items, &(&1.gap == 0)))
          |> assign(:names, Map.new(Graph.skills(graph), &{&1.id, &1.name}))
          |> assign(
            :paths,
            Map.new(Graph.skills(graph), &{&1.id, Enum.join(Graph.path(graph, &1.id), " › ")})
          )

        {:ok, socket}
    end
  end

  defp level_text(level), do: "#{level} · #{UserSkill.level_label(level)}"
end
