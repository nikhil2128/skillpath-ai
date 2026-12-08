defmodule SkillpathAi.Repo.Migrations.CreateUserSkills do
  use Ecto.Migration

  def change do
    create table(:user_skills, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :skill_id, references(:skills, type: :integer, on_delete: :restrict), null: false
      add :level, :integer, null: false
      add :years_experience, :float
      add :notes, :text

      timestamps(type: :utc_datetime)
    end

    # Also serves lookups by user_id (leading column).
    create unique_index(:user_skills, [:user_id, :skill_id])
    create index(:user_skills, [:skill_id])
    create constraint(:user_skills, :level_in_range, check: "level BETWEEN 0 AND 4")

    create constraint(:user_skills, :years_experience_in_range,
             check:
               "years_experience IS NULL OR (years_experience >= 0 AND years_experience <= 60)"
           )
  end
end
