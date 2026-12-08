defmodule SkillpathAi.Repo.Migrations.CreateGoals do
  use Ecto.Migration

  def change do
    create table(:goals, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :title, :string, null: false
      add :kind, :string, null: false
      add :description, :text
      add :status, :string, null: false, default: "active"
      add :template_key, :string

      timestamps(type: :utc_datetime)
    end

    create index(:goals, [:user_id, :status])

    create table(:goal_skills, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :goal_id, references(:goals, type: :binary_id, on_delete: :delete_all), null: false
      add :skill_id, references(:skills, type: :integer, on_delete: :restrict), null: false
      add :required_level, :integer, null: false
      add :reason, :text
      add :origin, :string, null: false, default: "user"

      timestamps(type: :utc_datetime)
    end

    # Also serves lookups by goal_id (leading column).
    create unique_index(:goal_skills, [:goal_id, :skill_id])
    create index(:goal_skills, [:skill_id])

    create constraint(:goal_skills, :required_level_in_range,
             check: "required_level BETWEEN 1 AND 4"
           )
  end
end
