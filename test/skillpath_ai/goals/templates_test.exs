defmodule SkillpathAi.Goals.TemplatesTest do
  use ExUnit.Case, async: true

  alias SkillpathAi.Goals.{Goal, Templates}
  alias SkillpathAi.Skills.Importer

  @taxonomy_ids MapSet.new(Importer.source(), & &1["id"])

  test "there is a curated set with unique keys" do
    templates = Templates.all()
    assert length(templates) >= 5
    keys = Enum.map(templates, & &1.key)
    assert keys == Enum.uniq(keys)
  end

  for template <- Templates.all() do
    @template template

    describe "template #{template.key}" do
      test "is well formed" do
        t = @template
        assert t.title != ""
        assert t.kind in Goal.kinds()
        assert Enum.count(t.skills) >= 3
      end

      test "references only skills.json ids, once each, with valid levels and reasons" do
        t = @template
        ids = Enum.map(t.skills, & &1.skill_id)

        assert Enum.all?(ids, &MapSet.member?(@taxonomy_ids, &1))
        assert ids == Enum.uniq(ids)
        assert Enum.all?(t.skills, &(&1.required_level in 1..4))
        assert Enum.all?(t.skills, &(String.length(&1.reason) in 1..500))
      end
    end
  end

  test "get/1" do
    assert %{key: "devops-engineer"} = Templates.get("devops-engineer")
    assert Templates.get("nope") == nil
  end
end
