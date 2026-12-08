# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :skillpath_ai, :scopes,
  user: [
    default: true,
    module: SkillpathAi.Accounts.Scope,
    assign_key: :current_scope,
    access_path: [:user, :id],
    schema_key: :user_id,
    schema_type: :binary_id,
    schema_table: :users,
    test_data_fixture: SkillpathAi.AccountsFixtures,
    test_setup_helper: :register_and_log_in_user
  ]

config :skillpath_ai,
  ecto_repos: [SkillpathAi.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :skillpath_ai, SkillpathAiWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: SkillpathAiWeb.ErrorHTML, json: SkillpathAiWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: SkillpathAi.PubSub,
  live_view: [signing_salt: "jGhTo2Ay"]

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
# Rate limits for sensitive authentication actions: policy: [kind: {limit, window_seconds}].
config :skillpath_ai, SkillpathAiWeb.AuthRateLimit,
  password_login: [ip: {20, 300}, email: {8, 300}],
  magic_link: [ip: {10, 600}, email: {3, 600}],
  registration: [ip: {10, 3600}, email: {3, 3600}],
  email_change: [user_id: {5, 3600}]

# Only enable behind exactly one trusted reverse proxy (see SkillpathAiWeb.ClientIp).
config :skillpath_ai, trust_proxy_headers: false

# AI learning assistant. The provider and model are configurable (decision D5).
# The API key is never set here: see config/runtime.exs (ANTHROPIC_API_KEY).
config :skillpath_ai, SkillpathAi.Assistant,
  provider: SkillpathAi.Assistant.Providers.Anthropic,
  model: "claude-sonnet-5-5",
  max_tokens: 700,
  connect_timeout: 3_000,
  receive_timeout: 20_000,
  max_retries: 2,
  # Soft limit: past it the user still gets deterministic fallback answers.
  ai_per_minute: 5,
  ai_per_day: 60,
  # Hard limit on questions of any kind (protects storage and CPU).
  ask_per_minute: 20,
  breaker_threshold: 3,
  breaker_cooldown_seconds: 60

config :skillpath_ai, SkillpathAi.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  skillpath_ai: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.3",
  skillpath_ai: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
