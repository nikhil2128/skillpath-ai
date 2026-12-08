defmodule SkillpathAi.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      SkillpathAiWeb.Telemetry,
      SkillpathAi.Repo,
      {DNSCluster, query: Application.get_env(:skillpath_ai, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: SkillpathAi.PubSub},
      SkillpathAi.Assistant.Guard,
      # Start a worker by calling: SkillpathAi.Worker.start_link(arg)
      # {SkillpathAi.Worker, arg},
      # Start to serve requests, typically the last entry
      SkillpathAiWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: SkillpathAi.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    SkillpathAiWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
