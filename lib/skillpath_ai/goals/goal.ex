defmodule SkillpathAi.Goals.Goal do
  @moduledoc """
  A learning target (role, project, stack or specialization) owned by one user.

  `user_id` and `template_key` are set by the `Goals` context, never cast from input.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias SkillpathAi.Goals.GoalSkill

  @type t :: %__MODULE__{}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @kinds [:role, :project, :stack, :specialization]

  schema "goals" do
    field :title, :string
    field :kind, Ecto.Enum, values: @kinds
    field :description, :string
    field :status, Ecto.Enum, values: [:active, :archived], default: :active
    field :template_key, :string

    # Filled by `Goals.list_goals/1`.
    field :skill_count, :integer, virtual: true

    belongs_to :user, SkillpathAi.Accounts.User
    has_many :goal_skills, GoalSkill

    timestamps(type: :utc_datetime)
  end

  @doc "Available goal kinds."
  def kinds, do: @kinds

  @doc "Changeset for the user-editable fields."
  def changeset(goal, attrs) do
    goal
    |> cast(attrs, [:title, :kind, :description])
    |> update_change(:title, &String.trim/1)
    |> update_change(:description, &blank_to_nil/1)
    |> validate_required([:title, :kind])
    |> validate_length(:title, min: 2, max: 120)
    |> validate_length(:description, max: 2000)
  end

  @doc "Changeset for archiving and restoring."
  def status_changeset(goal, status), do: change(goal, status: status)

  defp blank_to_nil(nil), do: nil

  defp blank_to_nil(text) do
    case String.trim(text) do
      "" -> nil
      trimmed -> trimmed
    end
  end
end
