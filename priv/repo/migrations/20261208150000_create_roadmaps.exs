defmodule SkillpathAi.Repo.Migrations.CreateRoadmaps do
  use Ecto.Migration

  def change do
    create table(:roadmaps, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :goal_id, references(:goals, type: :binary_id, on_delete: :delete_all), null: false
      add :inputs_hash, :string, null: false
      add :generated_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    # One live roadmap per goal (decision D11).
    create unique_index(:roadmaps, [:goal_id])
    create index(:roadmaps, [:user_id])

    create table(:roadmap_steps, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :roadmap_id, references(:roadmaps, type: :binary_id, on_delete: :delete_all),
        null: false

      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :skill_id, references(:skills, type: :integer, on_delete: :restrict), null: false
      add :position, :integer, null: false
      add :from_level, :integer, null: false
      add :target_level, :integer, null: false
      add :kind, :string, null: false
      add :reason, :text
      add :needed_by, {:array, :integer}, null: false, default: []
      add :effort_hours, :integer, null: false
      add :status, :string, null: false, default: "pending"
      add :completed_level, :integer
      add :completed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:roadmap_steps, [:roadmap_id, :skill_id])
    create index(:roadmap_steps, [:roadmap_id, :position])
    create index(:roadmap_steps, [:user_id])
    create index(:roadmap_steps, [:skill_id])

    create constraint(:roadmap_steps, :levels_in_range,
             check: "from_level BETWEEN 0 AND 4 AND target_level BETWEEN 1 AND 4"
           )

    create constraint(:roadmap_steps, :completed_level_in_range,
             check: "completed_level IS NULL OR completed_level BETWEEN 1 AND 4"
           )
  end
end
