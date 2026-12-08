defmodule SkillpathAi.Profiles.UserSkill do
  @moduledoc """
  A user's self-assessed proficiency in one taxonomy skill.

  An absent row is equivalent to level 0, an explicit level 0 row means the
  user recorded "not familiar". `user_id` is never cast from input; it is set
  from the authenticated scope by the `Profiles` context.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias SkillpathAi.Skills.Skill

  @type t :: %__MODULE__{}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @levels %{
    0 => "Not familiar",
    1 => "Beginner",
    2 => "Intermediate",
    3 => "Advanced",
    4 => "Expert"
  }

  schema "user_skills" do
    field :level, :integer
    field :years_experience, :float
    field :notes, :string

    belongs_to :user, SkillpathAi.Accounts.User
    belongs_to :skill, Skill, type: :integer

    timestamps(type: :utc_datetime)
  end

  @doc "Proficiency levels as `{level, label}` pairs, lowest first."
  def levels, do: Enum.sort(@levels)

  @doc "Human label for a level (0..4)."
  def level_label(level) when is_map_key(@levels, level), do: Map.fetch!(@levels, level)

  @doc "Changeset for adding a skill to a profile (`skill_id` is accepted here only)."
  def create_changeset(user_skill, attrs) do
    user_skill
    |> cast(attrs, [:skill_id, :level, :years_experience, :notes])
    |> validate_required([:skill_id, :level])
    |> validate_common()
    |> assoc_constraint(:skill)
    |> unique_constraint(:skill_id,
      name: :user_skills_user_id_skill_id_index,
      message: "is already in your profile"
    )
  end

  @doc "Changeset for editing an entry (the skill itself cannot change)."
  def update_changeset(user_skill, attrs) do
    user_skill
    |> cast(attrs, [:level, :years_experience, :notes])
    |> validate_required([:level])
    |> validate_common()
  end

  defp validate_common(changeset) do
    changeset
    |> validate_inclusion(:level, Map.keys(@levels), message: "must be between 0 and 4")
    |> validate_number(:years_experience,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 60
    )
    |> update_change(:notes, &normalize_notes/1)
    |> validate_length(:notes, max: 2000)
  end

  defp normalize_notes(nil), do: nil

  defp normalize_notes(notes) do
    case String.trim(notes) do
      "" -> nil
      trimmed -> trimmed
    end
  end
end
