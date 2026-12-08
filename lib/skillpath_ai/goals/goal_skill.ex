defmodule SkillpathAi.Goals.GoalSkill do
  @moduledoc """
  One skill a goal requires, at a minimum proficiency (1..4), with the reason why.

  Prerequisites implied by the dependency graph are *not* stored here; the
  analysis engine derives them.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @type t :: %__MODULE__{}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "goal_skills" do
    field :required_level, :integer
    field :reason, :string
    field :origin, Ecto.Enum, values: [:template, :user], default: :user

    belongs_to :goal, SkillpathAi.Goals.Goal
    belongs_to :skill, SkillpathAi.Skills.Skill, type: :integer

    timestamps(type: :utc_datetime)
  end

  @doc "Changeset for adding a requirement (`skill_id` is accepted here only)."
  def create_changeset(goal_skill, attrs) do
    goal_skill
    |> cast(attrs, [:skill_id, :required_level, :reason])
    |> validate_required([:skill_id, :required_level])
    |> validate_common()
    |> assoc_constraint(:skill)
    |> unique_constraint(:skill_id,
      name: :goal_skills_goal_id_skill_id_index,
      message: "is already required by this goal"
    )
  end

  @doc "Changeset for editing a requirement (the skill cannot change)."
  def update_changeset(goal_skill, attrs) do
    goal_skill
    |> cast(attrs, [:required_level, :reason])
    |> validate_required([:required_level])
    |> validate_common()
  end

  defp validate_common(changeset) do
    changeset
    |> validate_inclusion(:required_level, 1..4, message: "must be between 1 and 4")
    |> update_change(:reason, &blank_to_nil/1)
    |> validate_length(:reason, max: 500)
  end

  defp blank_to_nil(nil), do: nil

  defp blank_to_nil(text) do
    case String.trim(text) do
      "" -> nil
      trimmed -> trimmed
    end
  end
end
