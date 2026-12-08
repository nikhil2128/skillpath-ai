defmodule SkillpathAi.Assistant.Conversation do
  @moduledoc "The assistant conversation attached to one of a user's goals."
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "conversations" do
    belongs_to :user, SkillpathAi.Accounts.User
    belongs_to :goal, SkillpathAi.Goals.Goal
    has_many :messages, SkillpathAi.Assistant.Message

    timestamps(type: :utc_datetime)
  end
end
