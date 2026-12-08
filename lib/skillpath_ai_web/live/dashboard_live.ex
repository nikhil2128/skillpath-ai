defmodule SkillpathAiWeb.DashboardLive do
  use SkillpathAiWeb, :live_view

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        Dashboard
        <:subtitle>Your skills, goals and learning progress at a glance.</:subtitle>
      </.header>

      <div id="dashboard-empty" class="card border border-base-300 bg-base-100">
        <div class="card-body items-center text-center">
          <.icon name="hero-sparkles" class="size-10 text-primary" />
          <h2 class="card-title">Nothing here yet</h2>
          <p class="text-base-content/70">
            Add your skills and set a goal to see your gaps and roadmap.
          </p>
          <.link navigate={~p"/skills"} class="btn btn-primary btn-sm">Add your skills</.link>
        </div>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :page_title, "Dashboard")}
  end
end
