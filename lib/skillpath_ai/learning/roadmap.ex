defmodule SkillpathAi.Learning.Roadmap do
  @moduledoc "The single live roadmap of one goal, reconciled in place (decision D11)."
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "roadmaps" do
    field :inputs_hash, :string
    field :generated_at, :utc_datetime

    belongs_to :user, SkillpathAi.Accounts.User
    belongs_to :goal, SkillpathAi.Goals.Goal
    has_many :steps, SkillpathAi.Learning.RoadmapStep

    timestamps(type: :utc_datetime)
  end
end
