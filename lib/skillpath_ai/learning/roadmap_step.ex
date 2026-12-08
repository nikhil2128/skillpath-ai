defmodule SkillpathAi.Learning.RoadmapStep do
  @moduledoc """
  One learning step: raise a skill from `from_level` to `target_level`.

  `completed_level` records the target that the user marked as done and is the
  only thing that survives recalculation of a step (see `Analysis.Reconcile`).
  Completing a step never changes the user's profile (decision D3).
  """
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "roadmap_steps" do
    field :position, :integer
    field :from_level, :integer
    field :target_level, :integer
    field :kind, Ecto.Enum, values: [:required, :prerequisite]
    field :reason, :string
    field :needed_by, {:array, :integer}, default: []
    field :effort_hours, :integer
    field :status, Ecto.Enum, values: [:pending, :completed, :archived], default: :pending
    field :completed_level, :integer
    field :completed_at, :utc_datetime

    belongs_to :roadmap, SkillpathAi.Learning.Roadmap
    belongs_to :user, SkillpathAi.Accounts.User
    belongs_to :skill, SkillpathAi.Skills.Skill, type: :integer

    timestamps(type: :utc_datetime)
  end
end
