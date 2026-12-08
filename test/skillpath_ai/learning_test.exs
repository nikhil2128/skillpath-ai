defmodule SkillpathAi.LearningTest do
  use SkillpathAi.DataCase, async: false

  import SkillpathAi.AccountsFixtures

  alias SkillpathAi.{Goals, Learning, Profiles, Skills}
  alias SkillpathAi.Learning.{Roadmap, RoadmapStep}

  @javascript 7
  @node 33
  @next 113
  @sql 92

  setup do
    Skills.clear_graph_cache()
    {:ok, _} = Skills.import_taxonomy()
    on_exit(&Skills.clear_graph_cache/0)

    scope = user_scope_fixture()
    {:ok, goal} = Goals.create_goal(scope, %{title: "Full-stack", kind: :role})

    {:ok, req} =
      Goals.add_goal_skill(scope, goal, %{skill_id: @next, required_level: 3, reason: "UI"})

    %{scope: scope, goal: goal, req: req}
  end

  defp steps!(scope, goal) do
    {:ok, roadmap} = Learning.sync_roadmap(scope, goal)
    Learning.list_steps(scope, roadmap)
  end

  defp skill_ids(steps), do: Enum.map(steps, & &1.skill_id)

  describe "gap_report/2" do
    test "analyses the goal against the user's profile", %{scope: scope, goal: goal} do
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @javascript, level: 2})
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @next, level: 1})

      assert {:ok, report} = Learning.gap_report(scope, goal)

      assert [
               %{skill_id: @javascript, status: :satisfied, kind: :prerequisite},
               %{skill_id: @node, status: :missing, kind: :prerequisite},
               %{skill_id: @next, status: :insufficient, gap: 2, reason: "UI"}
             ] = report.items
    end

    test "only the user's own profile is used", %{scope: scope, goal: goal} do
      {:ok, _} = Profiles.create_user_skill(user_scope_fixture(), %{skill_id: @next, level: 4})
      {:ok, report} = Learning.gap_report(scope, goal)
      assert report.summary.gaps == 3
    end

    test "refuses to analyse another user's goal", %{goal: goal} do
      assert_raise MatchError, fn -> Learning.gap_report(user_scope_fixture(), goal) end
    end
  end

  describe "sync_roadmap/2" do
    test "creates an ordered roadmap with effort and reasons", %{scope: scope, goal: goal} do
      {active, archived} = steps!(scope, goal)

      assert archived == []
      assert skill_ids(active) == [@javascript, @node, @next]
      assert Enum.map(active, & &1.position) == [1, 2, 3]
      assert Enum.all?(active, &(&1.status == :pending))

      next = List.last(active)

      assert {next.kind, next.reason, next.from_level, next.target_level, next.effort_hours} ==
               {:required, "UI", 0, 3, 140}

      assert [%{kind: :prerequisite, needed_by: [@next], target_level: 1}, _, _] = active
    end

    test "is idempotent and does not write when nothing changed", %{scope: scope, goal: goal} do
      {:ok, first} = Learning.sync_roadmap(scope, goal)
      before_ids = scope |> Learning.list_steps(first) |> elem(0) |> Enum.map(& &1.id)

      {:ok, second} = Learning.sync_roadmap(scope, goal)
      assert second.id == first.id
      assert second.generated_at == first.generated_at
      assert scope |> Learning.list_steps(second) |> elem(0) |> Enum.map(& &1.id) == before_ids
      assert Repo.aggregate(Roadmap, :count) == 1
    end

    test "each goal gets its own roadmap and progress (D4)", %{scope: scope, goal: goal} do
      {:ok, other_goal} = Goals.create_goal(scope, %{title: "Data", kind: :role})
      {:ok, _} = Goals.add_goal_skill(scope, other_goal, %{skill_id: @sql, required_level: 2})

      {a, _} = steps!(scope, goal)
      {b, _} = steps!(scope, other_goal)
      assert skill_ids(b) == [@sql]
      assert length(a) == 3

      {:ok, _} = Learning.complete_step(scope, hd(a).id)
      {b_after, _} = steps!(scope, other_goal)
      assert Enum.all?(b_after, &(&1.status == :pending))
    end

    test "refuses another user's goal", %{goal: goal} do
      assert_raise MatchError, fn -> Learning.sync_roadmap(user_scope_fixture(), goal) end
    end

    test "deleting a goal removes its roadmap", %{scope: scope, goal: goal} do
      steps!(scope, goal)
      {:ok, _} = Goals.delete_goal(scope, goal)
      assert Repo.aggregate(Roadmap, :count) == 0
      assert Repo.aggregate(RoadmapStep, :count) == 0
    end
  end

  describe "recalculation preserves progress (D11)" do
    setup %{scope: scope, goal: goal} do
      {active, _} = steps!(scope, goal)
      %{active: active}
    end

    defp step_for(steps, skill_id), do: Enum.find(steps, &(&1.skill_id == skill_id))

    test "a completed step stays completed when other requirements change", %{
      scope: scope,
      goal: goal,
      active: active
    } do
      {:ok, _} = Learning.complete_step(scope, step_for(active, @node).id)
      {:ok, _} = Goals.add_goal_skill(scope, goal, %{skill_id: @sql, required_level: 2})

      {after_, _} = steps!(scope, goal)
      assert step_for(after_, @node).status == :completed
      assert step_for(after_, @sql).status == :pending
      assert skill_ids(after_) |> Enum.sort() == Enum.sort([@javascript, @node, @next, @sql])
    end

    test "completion survives reordering", %{scope: scope, goal: goal, active: active} do
      {:ok, _} = Learning.complete_step(scope, step_for(active, @next).id)
      {:ok, _} = Profiles.create_user_skill(scope, %{skill_id: @javascript, level: 1})

      {after_, _} = steps!(scope, goal)
      assert skill_ids(after_) == [@node, @next]
      assert Enum.map(after_, & &1.position) == [1, 2]
      assert step_for(after_, @next).status == :completed
    end

    test "raising the target re-opens a completed step", %{
      scope: scope,
      goal: goal,
      req: req,
      active: active
    } do
      {:ok, _} = Learning.complete_step(scope, step_for(active, @next).id)
      {:ok, _} = Goals.update_goal_skill(scope, goal, req, %{required_level: 4})

      {after_, _} = steps!(scope, goal)
      step = step_for(after_, @next)
      assert {step.status, step.target_level, step.completed_level} == {:pending, 4, 3}
    end

    test "lowering the target keeps it completed", %{
      scope: scope,
      goal: goal,
      req: req,
      active: active
    } do
      {:ok, _} = Learning.complete_step(scope, step_for(active, @next).id)
      {:ok, _} = Goals.update_goal_skill(scope, goal, req, %{required_level: 2})

      {after_, _} = steps!(scope, goal)
      assert step_for(after_, @next).status == :completed
    end

    test "dropping a requirement deletes pending steps and archives completed ones", %{
      scope: scope,
      goal: goal,
      req: req,
      active: active
    } do
      {:ok, _} = Learning.complete_step(scope, step_for(active, @node).id)
      {:ok, _} = Goals.remove_goal_skill(scope, goal, req)

      {after_, archived} = steps!(scope, goal)
      assert after_ == []
      assert [%{skill_id: @node, status: :archived, completed_level: 1}] = archived
      assert Repo.aggregate(RoadmapStep, :count) == 1
    end

    test "an archived step is restored if its skill returns to the plan", %{
      scope: scope,
      goal: goal,
      req: req,
      active: active
    } do
      {:ok, _} = Learning.complete_step(scope, step_for(active, @node).id)
      {:ok, _} = Goals.remove_goal_skill(scope, goal, req)
      steps!(scope, goal)

      {:ok, _} = Goals.add_goal_skill(scope, goal, %{skill_id: @next, required_level: 2})
      {after_, archived} = steps!(scope, goal)

      assert archived == []
      assert step_for(after_, @node).status == :completed
    end

    test "meeting a requirement via the profile archives completed steps (D3 flow)", %{
      scope: scope,
      goal: goal,
      active: active
    } do
      {:ok, _} = Learning.complete_step(scope, step_for(active, @next).id)
      {:ok, _} = Profiles.raise_level(scope, @next, 3)

      {after_, archived} = steps!(scope, goal)
      assert @next not in skill_ids(after_)
      assert [%{skill_id: @next, status: :archived}] = archived
    end
  end

  describe "completing steps (D3)" do
    setup %{scope: scope, goal: goal} do
      {active, _} = steps!(scope, goal)
      %{active: active}
    end

    test "completing records the level and never changes the profile", %{
      scope: scope,
      active: active
    } do
      step = step_for(active, @next)
      assert {:ok, done} = Learning.complete_step(scope, step.id)

      assert {done.status, done.completed_level} == {:completed, 3}
      assert done.completed_at
      assert Profiles.list_user_skills(scope) == []
    end

    test "cannot complete twice, and reopening clears completion", %{scope: scope, active: active} do
      id = step_for(active, @next).id
      {:ok, _} = Learning.complete_step(scope, id)
      assert {:error, :not_found} = Learning.complete_step(scope, id)

      assert {:ok, reopened} = Learning.reopen_step(scope, id)

      assert {reopened.status, reopened.completed_level, reopened.completed_at} ==
               {:pending, nil, nil}

      assert {:error, :not_found} = Learning.reopen_step(scope, id)
    end

    test "other users cannot complete or reopen my steps", %{scope: scope, active: active} do
      id = hd(active).id
      stranger = user_scope_fixture()

      assert {:error, :not_found} = Learning.complete_step(stranger, id)
      {:ok, _} = Learning.complete_step(scope, id)
      assert {:error, :not_found} = Learning.reopen_step(stranger, id)
      assert Learning.get_step(stranger, id) == nil
      assert %{status: :completed} = Learning.get_step(scope, id)
    end

    test "malformed ids are rejected", %{scope: scope} do
      assert {:error, :not_found} = Learning.complete_step(scope, "nope")
      assert {:error, :not_found} = Learning.reopen_step(scope, Ecto.UUID.generate())
    end
  end

  describe "Profiles.raise_level/3" do
    test "creates, raises and never lowers", %{scope: scope} do
      assert {:ok, %{level: 2}} = Profiles.raise_level(scope, @node, 2)
      assert {:ok, %{level: 3}} = Profiles.raise_level(scope, @node, 3)
      assert {:ok, %{level: 3}} = Profiles.raise_level(scope, @node, 1)
      assert [%{level: 3}] = Profiles.list_user_skills(scope)
    end
  end

  describe "progress and next step" do
    test "progress/1 and next_step/1", %{scope: scope, goal: goal} do
      {active, _} = steps!(scope, goal)

      assert %{total: 3, completed: 0, percent: 0, remaining_hours: 180} =
               Learning.progress(active)

      assert Learning.next_step(active).skill_id == @javascript

      {:ok, _} = Learning.complete_step(scope, hd(active).id)
      {active, _} = steps!(scope, goal)

      assert %{total: 3, completed: 1, percent: 33, remaining_hours: 160} =
               Learning.progress(active)

      assert Learning.next_step(active).skill_id == @node
    end

    test "empty and fully completed", %{scope: scope, goal: goal} do
      assert %{total: 0, percent: 0} = Learning.progress([])
      assert Learning.next_step([]) == nil

      {active, _} = steps!(scope, goal)
      for s <- active, do: {:ok, _} = Learning.complete_step(scope, s.id)
      {active, _} = steps!(scope, goal)
      assert %{percent: 100, remaining_hours: 0} = Learning.progress(active)
      assert Learning.next_step(active) == nil
    end

    test "goal_progress/1 aggregates per goal for the current user only", %{
      scope: scope,
      goal: goal
    } do
      {active, _} = steps!(scope, goal)
      {:ok, _} = Learning.complete_step(scope, hd(active).id)

      stranger = user_scope_fixture()
      {:ok, theirs} = Goals.create_goal(stranger, %{title: "Theirs", kind: :role})
      {:ok, _} = Goals.add_goal_skill(stranger, theirs, %{skill_id: @sql, required_level: 2})
      steps!(stranger, theirs)

      progress = Learning.goal_progress(scope)
      assert Map.keys(progress) == [goal.id]

      assert %{total: 3, completed: 1, percent: 33, next: %{skill_id: @node, name: "Node.js"}} =
               progress[goal.id]
    end
  end
end
