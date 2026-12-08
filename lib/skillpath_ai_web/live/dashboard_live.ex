defmodule SkillpathAiWeb.DashboardLive do
  @moduledoc "Overview of the user's skills, active goals, progress and next recommended steps."
  use SkillpathAiWeb, :live_view

  alias SkillpathAi.Goals
  alias SkillpathAi.Learning
  alias SkillpathAi.Profiles
  alias SkillpathAi.Profiles.UserSkill

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        Dashboard
        <:subtitle>Your skills, goals and learning progress at a glance.</:subtitle>
      </.header>

      <div
        :if={@skill_count == 0 && @goals == []}
        id="dashboard-empty"
        class="card border border-base-300 bg-base-100"
      >
        <div class="card-body items-center text-center">
          <.icon name="hero-sparkles" class="size-10 text-primary" />
          <h2 class="card-title">Nothing here yet</h2>
          <p class="text-base-content/70">
            Add your skills and set a goal to see your gaps and roadmap.
          </p>
          <div class="flex gap-2">
            <.link navigate={~p"/skills"} class="btn btn-primary btn-sm">Add your skills</.link>
            <.link navigate={~p"/goals"} class="btn btn-ghost btn-sm">Choose a goal</.link>
          </div>
        </div>
      </div>

      <section
        :if={@skill_count > 0 || @goals != []}
        aria-label="Overview"
        id="dashboard-stats"
        class="stats stats-vertical w-full border border-base-300 bg-base-100 sm:stats-horizontal"
      >
        <div class="stat">
          <div class="stat-title">Skills rated</div>
          <div class="stat-value">{@skill_count}</div>
          <div class="stat-desc whitespace-normal">
            <.link navigate={~p"/skills"} class="link">Manage skills</.link>
          </div>
        </div>
        <div class="stat">
          <div class="stat-title">Active goals</div>
          <div class="stat-value">{length(@goals)}</div>
          <div class="stat-desc whitespace-normal">
            <.link navigate={~p"/goals"} class="link">Manage goals</.link>
          </div>
        </div>
      </section>

      <p :if={@skill_count > 0 && @goals == []} id="dashboard-no-goals" class="text-base-content/70">
        You have not chosen a goal yet.
        <.link navigate={~p"/goals"} class="link">Pick one to get a roadmap.</.link>
      </p>

      <section :if={@goals != []} aria-labelledby="goals-title" class="space-y-3">
        <h2 id="goals-title" class="text-xl font-semibold">Your goals</h2>
        <ul id="dashboard-goals" class="space-y-3">
          <li
            :for={goal <- @goals}
            id={"dashboard-goal-#{goal.id}"}
            class="card border border-base-300 bg-base-100"
          >
            <div class="card-body gap-2 p-4">
              <div class="flex flex-wrap items-center justify-between gap-2">
                <.link navigate={~p"/goals/#{goal.id}"} class="font-semibold hover:underline">{goal.title}</.link>
                <div class="flex gap-2">
                  <.link navigate={~p"/goals/#{goal.id}/gap"} class="btn btn-ghost btn-xs">Gap analysis</.link>
                  <.link navigate={~p"/goals/#{goal.id}/assistant"} class="btn btn-ghost btn-xs">Assistant</.link>
                  <.link navigate={~p"/goals/#{goal.id}/roadmap"} class="btn btn-primary btn-xs">Roadmap</.link>
                </div>
              </div>

              <div :if={@progress[goal.id]} class="space-y-1">
                <progress
                  class="progress progress-primary w-full"
                  value={@progress[goal.id].completed}
                  max={max(@progress[goal.id].total, 1)}
                  aria-label={"Progress for #{goal.title}"}
                />
                <p class="text-sm text-base-content/70">
                  {@progress[goal.id].completed} of {@progress[goal.id].total} steps completed ({@progress[
                    goal.id
                  ].percent}%)
                </p>
                <p :if={@progress[goal.id].next} class="text-sm">
                  <span class="font-medium">Next:</span>
                  {@progress[goal.id].next.name}
                  <span class="text-base-content/70">→ {level_text(
                    @progress[goal.id].next.target_level
                  )}</span>
                </p>
              </div>
              <p :if={is_nil(@progress[goal.id])} class="text-sm text-base-content/70">
                {goal.skill_count} required skills. Open the roadmap to get started.
              </p>
            </div>
          </li>
        </ul>
      </section>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    scope = socket.assigns.current_scope

    goals = scope |> Goals.list_goals() |> Enum.filter(&(&1.status == :active))

    socket =
      socket
      |> assign(:page_title, "Dashboard")
      |> assign(:goals, goals)
      |> assign(:skill_count, Profiles.count_user_skills(scope))
      |> assign(:progress, Learning.goal_progress(scope))

    {:ok, socket}
  end

  defp level_text(level), do: "#{level} · #{UserSkill.level_label(level)}"
end
