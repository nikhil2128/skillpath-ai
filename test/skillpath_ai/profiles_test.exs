defmodule SkillpathAi.ProfilesTest do
  use SkillpathAi.DataCase, async: false

  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.Profiles
  alias SkillpathAi.Profiles.UserSkill
  alias SkillpathAi.Skills

  @javascript 7
  @node 33
  @unknown_skill 999_999

  setup do
    Skills.clear_graph_cache()
    {:ok, _} = Skills.import_taxonomy()
    on_exit(&Skills.clear_graph_cache/0)
    %{scope: user_scope_fixture(), other: user_scope_fixture()}
  end

  describe "create_user_skill/2" do
    test "creates an entry owned by the scope's user", %{scope: scope} do
      assert {:ok, us} =
               Profiles.create_user_skill(scope, %{
                 skill_id: @javascript,
                 level: 3,
                 years_experience: 4.5,
                 notes: "  Daily use  "
               })

      assert us.user_id == scope.user.id
      assert us.level == 3
      assert us.notes == "Daily use"
    end

    test "accepts level 0 (not familiar) and blank notes", %{scope: scope} do
      assert {:ok, us} =
               Profiles.create_user_skill(scope, %{skill_id: @node, level: 0, notes: "   "})

      assert us.level == 0
      assert us.notes == nil
    end

    test "ignores a client-supplied user_id", %{scope: scope, other: other} do
      assert {:ok, us} =
               Profiles.create_user_skill(scope, %{
                 "skill_id" => @node,
                 "level" => 1,
                 "user_id" => other.user.id
               })

      assert us.user_id == scope.user.id
      assert Profiles.list_user_skills(other) == []
    end

    test "requires skill and level", %{scope: scope} do
      assert {:error, cs} = Profiles.create_user_skill(scope, %{})
      assert %{skill_id: ["can't be blank"], level: ["can't be blank"]} = errors_on(cs)
    end

    test "rejects out-of-range levels and years", %{scope: scope} do
      for level <- [-1, 5] do
        assert {:error, cs} = Profiles.create_user_skill(scope, %{skill_id: @node, level: level})
        assert %{level: ["must be between 0 and 4"]} = errors_on(cs)
      end

      for years <- [-1, 61] do
        assert {:error, cs} =
                 Profiles.create_user_skill(scope, %{
                   skill_id: @node,
                   level: 1,
                   years_experience: years
                 })

        assert %{years_experience: [_]} = errors_on(cs)
      end
    end

    test "rejects overly long notes", %{scope: scope} do
      attrs = %{skill_id: @node, level: 1, notes: String.duplicate("a", 2001)}
      assert {:error, cs} = Profiles.create_user_skill(scope, attrs)
      assert %{notes: [_]} = errors_on(cs)
    end

    test "rejects unknown skills", %{scope: scope} do
      assert {:error, cs} =
               Profiles.create_user_skill(scope, %{skill_id: @unknown_skill, level: 1})

      assert %{skill: ["does not exist"]} = errors_on(cs)
    end

    test "a skill can only be added once per user", %{scope: scope, other: other} do
      assert {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @node, level: 1})
      assert {:error, cs} = Profiles.create_user_skill(scope, %{skill_id: @node, level: 2})
      assert %{skill_id: ["is already in your profile"]} = errors_on(cs)

      # Another user may add the same skill.
      assert {:ok, _} = Profiles.create_user_skill(other, %{skill_id: @node, level: 2})
    end
  end

  describe "listing and lookup" do
    test "list_user_skills/1 is ordered by skill name and preloads skills", %{scope: scope} do
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @node, level: 1})
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @javascript, level: 2})

      assert [%{skill: %{name: "JavaScript"}}, %{skill: %{name: "Node.js"}}] =
               Profiles.list_user_skills(scope)
    end

    test "levels_by_skill/1 maps skill ids to levels", %{scope: scope} do
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @node, level: 2})
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @javascript, level: 0})
      assert Profiles.levels_by_skill(scope) == %{@node => 2, @javascript => 0}
    end

    test "get_user_skill/2 returns own entries only", %{scope: scope, other: other} do
      {:ok, us} = Profiles.create_user_skill(scope, %{skill_id: @node, level: 2})

      assert %UserSkill{id: id} = Profiles.get_user_skill(scope, us.id)
      assert id == us.id
      assert Profiles.get_user_skill(other, us.id) == nil
      assert Profiles.get_user_skill(scope, "not-a-uuid") == nil
      assert Profiles.get_user_skill(scope, Ecto.UUID.generate()) == nil
    end
  end

  describe "update_user_skill/3 and delete_user_skill/2" do
    setup %{scope: scope} do
      {:ok, us} = Profiles.create_user_skill(scope, %{skill_id: @node, level: 1})
      %{us: us}
    end

    test "updates level, years and notes but never the skill", %{scope: scope, us: us} do
      assert {:ok, updated} =
               Profiles.update_user_skill(scope, us, %{
                 level: 4,
                 years_experience: 6,
                 notes: "lead",
                 skill_id: @javascript
               })

      assert {updated.level, updated.years_experience, updated.notes} == {4, 6.0, "lead"}
      assert updated.skill_id == @node
    end

    test "validates on update", %{scope: scope, us: us} do
      assert {:error, cs} = Profiles.update_user_skill(scope, us, %{level: 9})
      assert %{level: [_]} = errors_on(cs)
    end

    test "refuses to touch another user's entry", %{other: other, us: us} do
      assert_raise MatchError, fn -> Profiles.update_user_skill(other, us, %{level: 4}) end
      assert_raise MatchError, fn -> Profiles.delete_user_skill(other, us) end
      assert Repo.get!(UserSkill, us.id).level == 1
    end

    test "deletes own entry", %{scope: scope, us: us} do
      assert {:ok, _} = Profiles.delete_user_skill(scope, us)
      assert Profiles.list_user_skills(scope) == []
    end

    test "deleting the user removes their entries", %{scope: scope} do
      Repo.delete!(scope.user)
      assert Repo.aggregate(UserSkill, :count) == 0
    end
  end
end
