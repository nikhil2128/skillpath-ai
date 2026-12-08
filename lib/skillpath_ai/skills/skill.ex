defmodule SkillpathAi.Skills.Skill do
  @moduledoc "A node of the read-only skill taxonomy imported from `skills.json`."
  use Ecto.Schema

  @type t :: %__MODULE__{}

  @primary_key {:id, :integer, autogenerate: false}
  @foreign_key_type :integer
  schema "skills" do
    field :name, :string
    field :depth, :integer
    belongs_to :parent, __MODULE__

    timestamps(type: :utc_datetime)
  end
end
