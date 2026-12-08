defmodule SkillpathAi.Assistant.Message do
  @moduledoc "One message of a conversation. `source` tells AI output from deterministic fallback."
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "messages" do
    field :role, Ecto.Enum, values: [:user, :assistant]
    field :content, :string
    field :source, Ecto.Enum, values: [:ai, :fallback]

    belongs_to :conversation, SkillpathAi.Assistant.Conversation
    belongs_to :user, SkillpathAi.Accounts.User

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
