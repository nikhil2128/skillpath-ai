defmodule SkillpathAi.GoalsTest do
  use SkillpathAi.DataCase, async: false

  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.Goals
  alias SkillpathAi.Goals.{Goal, GoalSkill, Templates}
  alias SkillpathAi.Skills

  @javascript 7
  @node 33

  setup do
    Skills.clear_graph_cache()
    {:ok, _} = Skills.import_taxonomy()
    on_exit(&Skills.clear_graph_cache/0)
    %{scope: user_scope_fixture(), other: user_scope_fixture()}
  end

  defp goal!(scope, attrs \\ %{}) do
    {:ok, goal} = Goals.create_goal(scope, Map.merge(%{title: "Backend", kind: :role}, attrs))
    goal
  end

  describe "create_goal/2" do
    test "creates an active goal owned by the scope's user", %{scope: scope} do
      assert {:ok, goal} =
               Goals.create_goal(scope, %{
                 title: "  Learn Elixir ",
                 kind: "stack",
                 description: " "
               })

      assert goal.user_id == scope.user.id
      assert goal.title == "Learn Elixir"
      assert goal.kind == :stack
      assert goal.status == :active
      assert goal.description == nil
      assert goal.template_key == nil
    end

    test "validates input", %{scope: scope} do
      assert {:error, cs} = Goals.create_goal(scope, %{})
      assert %{title: ["can't be blank"], kind: ["can't be blank"]} = errors_on(cs)

      assert {:error, cs} = Goals.create_goal(scope, %{title: "x", kind: :role})
      assert %{title: [_]} = errors_on(cs)

      assert {:error, cs} = Goals.create_goal(scope, %{title: "Ok", kind: :banana})
      assert %{kind: ["is invalid"]} = errors_on(cs)

      long = String.duplicate("a", 2001)

      assert {:error, cs} =
               Goals.create_goal(scope, %{title: "Ok", kind: :role, description: long})

      assert %{description: [_]} = errors_on(cs)
    end

    test "ignores client-supplied user_id, status and template_key", %{scope: scope, other: other} do
      {:ok, goal} =
        Goals.create_goal(scope, %{
          "title" => "Mine",
          "kind" => "role",
          "user_id" => other.user.id,
          "status" => "archived",
          "template_key" => "devops-engineer"
        })

      assert goal.user_id == scope.user.id
      assert goal.status == :active
      assert goal.template_key == nil
    end

    test "enforces a per-user goal limit", %{scope: scope, other: other} do
      for i <- 1..Goals.max_goals(), do: goal!(scope, %{title: "Goal #{i}"})

      assert {:error, cs} = Goals.create_goal(scope, %{title: "One too many", kind: :role})
      assert %{title: [msg]} = errors_on(cs)
      assert msg =~ "limit"
      assert {:error, _} = Goals.create_goal_from_template(scope, "devops-engineer")

      # Other users are unaffected.
      assert {:ok, _} = Goals.create_goal(other, %{title: "Fine", kind: :role})
    end
  end

  describe "create_goal_from_template/2" do
    test "copies every template requirement", %{scope: scope} do
      template = Templates.get("backend-engineer-nodejs")
      assert {:ok, goal} = Goals.create_goal_from_template(scope, template.key)

      assert goal.title == template.title
      assert goal.template_key == template.key

      reqs = Goals.list_goal_skills(scope, goal)
      assert length(reqs) == length(template.skills)
      assert Enum.all?(reqs, &(&1.origin == :template))

      assert Goals.requirements(scope, goal)[@node] == %{
               level: 3,
               reason: "The runtime for the services you build."
             }
    end

    test "rejects unknown templates and creates nothing", %{scope: scope} do
      assert {:error, :unknown_template} = Goals.create_goal_from_template(scope, "nope")
      assert Goals.list_goals(scope) == []
    end

    test "the same template can be used twice as independent goals", %{scope: scope} do
      {:ok, a} = Goals.create_goal_from_template(scope, "devops-engineer")
      {:ok, b} = Goals.create_goal_from_template(scope, "devops-engineer")
      refute a.id == b.id

      [req | _] = Goals.list_goal_skills(scope, a)
      {:ok, _} = Goals.remove_goal_skill(scope, a, req)

      assert length(Goals.list_goal_skills(scope, b)) ==
               length(Goals.list_goal_skills(scope, a)) + 1
    end
  end

  describe "listing and lookup" do
    test "list_goals/1 returns own goals with skill counts, active first", %{
      scope: scope,
      other: other
    } do
      a = goal!(scope, %{title: "Alpha"})
      {:ok, _} = Goals.add_goal_skill(scope, a, %{skill_id: @node, required_level: 3})
      {:ok, _} = Goals.add_goal_skill(scope, a, %{skill_id: @javascript, required_level: 2})
      b = goal!(scope, %{title: "Beta"})
      {:ok, _} = Goals.set_goal_status(scope, b, :archived)
      goal!(other, %{title: "Not mine"})

      assert [
               %{title: "Alpha", skill_count: 2},
               %{title: "Beta", skill_count: 0, status: :archived}
             ] =
               Goals.list_goals(scope)
    end

    test "get_goal/2 returns own goals only", %{scope: scope, other: other} do
      goal = goal!(scope)
      assert %Goal{} = Goals.get_goal(scope, goal.id)
      assert Goals.get_goal(other, goal.id) == nil
      assert Goals.get_goal(scope, "not-a-uuid") == nil
      assert Goals.get_goal(scope, Ecto.UUID.generate()) == nil
    end
  end

  describe "goal updates" do
    test "update, archive, restore and delete", %{scope: scope} do
      goal = goal!(scope)
      {:ok, goal} = Goals.update_goal(scope, goal, %{title: "Renamed", kind: :project})
      assert {goal.title, goal.kind} == {"Renamed", :project}

      {:ok, goal} = Goals.set_goal_status(scope, goal, :archived)
      assert goal.status == :archived
      {:ok, goal} = Goals.set_goal_status(scope, goal, :active)
      assert goal.status == :active

      assert {:ok, _} = Goals.delete_goal(scope, goal)
      assert Goals.list_goals(scope) == []
    end

    test "deleting a goal removes its requirements", %{scope: scope} do
      {:ok, goal} = Goals.create_goal_from_template(scope, "devops-engineer")
      assert Repo.aggregate(GoalSkill, :count) > 0
      {:ok, _} = Goals.delete_goal(scope, goal)
      assert Repo.aggregate(GoalSkill, :count) == 0
    end

    test "other users cannot modify or delete a goal", %{scope: scope, other: other} do
      goal = goal!(scope)
      assert_raise MatchError, fn -> Goals.update_goal(other, goal, %{title: "Hacked"}) end
      assert_raise MatchError, fn -> Goals.set_goal_status(other, goal, :archived) end
      assert_raise MatchError, fn -> Goals.delete_goal(other, goal) end
      assert_raise MatchError, fn -> Goals.list_goal_skills(other, goal) end
      assert_raise MatchError, fn -> Goals.requirements(other, goal) end
      assert Repo.get!(Goal, goal.id).title == "Backend"
    end
  end

  describe "requirements" do
    setup %{scope: scope}, do: %{goal: goal!(scope)}

    test "adds a requirement", %{scope: scope, goal: goal} do
      assert {:ok, gs} =
               Goals.add_goal_skill(scope, goal, %{
                 skill_id: @node,
                 required_level: 3,
                 reason: " APIs "
               })

      assert {gs.origin, gs.reason, gs.goal_id} == {:user, "APIs", goal.id}
    end

    test "validates level, skill and reason", %{scope: scope, goal: goal} do
      for level <- [0, 5] do
        assert {:error, cs} =
                 Goals.add_goal_skill(scope, goal, %{skill_id: @node, required_level: level})

        assert %{required_level: ["must be between 1 and 4"]} = errors_on(cs)
      end

      assert {:error, cs} = Goals.add_goal_skill(scope, goal, %{})
      assert %{skill_id: [_], required_level: [_]} = errors_on(cs)

      assert {:error, cs} =
               Goals.add_goal_skill(scope, goal, %{skill_id: 999_999, required_level: 2})

      assert %{skill: ["does not exist"]} = errors_on(cs)

      long = String.duplicate("a", 501)

      assert {:error, cs} =
               Goals.add_goal_skill(scope, goal, %{
                 skill_id: @node,
                 required_level: 2,
                 reason: long
               })

      assert %{reason: [_]} = errors_on(cs)
    end

    test "a skill can be required once per goal only", %{scope: scope, goal: goal} do
      {:ok, _} = Goals.add_goal_skill(scope, goal, %{skill_id: @node, required_level: 2})

      assert {:error, cs} =
               Goals.add_goal_skill(scope, goal, %{skill_id: @node, required_level: 3})

      assert %{skill_id: ["is already required by this goal"]} = errors_on(cs)

      other_goal = goal!(scope, %{title: "Second"})

      assert {:ok, _} =
               Goals.add_goal_skill(scope, other_goal, %{skill_id: @node, required_level: 3})
    end

    test "updates level and reason but never the skill", %{scope: scope, goal: goal} do
      {:ok, gs} = Goals.add_goal_skill(scope, goal, %{skill_id: @node, required_level: 2})

      {:ok, gs} =
        Goals.update_goal_skill(scope, goal, gs, %{
          required_level: 4,
          reason: "lead",
          skill_id: @javascript
        })

      assert {gs.required_level, gs.reason, gs.skill_id} == {4, "lead", @node}
      assert {:error, cs} = Goals.update_goal_skill(scope, goal, gs, %{required_level: 0})
      assert %{required_level: [_]} = errors_on(cs)
    end

    test "get_goal_skill/3 is scoped to the goal", %{scope: scope, goal: goal} do
      {:ok, gs} = Goals.add_goal_skill(scope, goal, %{skill_id: @node, required_level: 2})
      second = goal!(scope, %{title: "Second"})

      assert %GoalSkill{} = Goals.get_goal_skill(scope, goal, gs.id)
      assert Goals.get_goal_skill(scope, second, gs.id) == nil
      assert Goals.get_goal_skill(scope, goal, "garbage") == nil
    end

    test "removes a requirement", %{scope: scope, goal: goal} do
      {:ok, gs} = Goals.add_goal_skill(scope, goal, %{skill_id: @node, required_level: 2})
      assert {:ok, _} = Goals.remove_goal_skill(scope, goal, gs)
      assert Goals.list_goal_skills(scope, goal) == []
    end

    test "other users cannot touch someone else's requirements", %{
      scope: scope,
      other: other,
      goal: goal
    } do
      {:ok, gs} = Goals.add_goal_skill(scope, goal, %{skill_id: @node, required_level: 2})

      assert_raise MatchError, fn ->
        Goals.add_goal_skill(other, goal, %{skill_id: @javascript, required_level: 1})
      end

      assert_raise MatchError, fn -> Goals.get_goal_skill(other, goal, gs.id) end

      assert_raise MatchError, fn ->
        Goals.update_goal_skill(other, goal, gs, %{required_level: 4})
      end

      assert_raise MatchError, fn -> Goals.remove_goal_skill(other, goal, gs) end

      # Passing your own goal with a foreign requirement is rejected too.
      mine = goal!(other, %{title: "Mine"})
      assert_raise MatchError, fn -> Goals.remove_goal_skill(other, mine, gs) end
      assert Repo.get!(GoalSkill, gs.id).required_level == 2
    end

    test "requirements/2 feeds the engine", %{scope: scope, goal: goal} do
      {:ok, _} =
        Goals.add_goal_skill(scope, goal, %{skill_id: @node, required_level: 3, reason: "why"})

      assert Goals.requirements(scope, goal) == %{@node => %{level: 3, reason: "why"}}
    end
  end
end
