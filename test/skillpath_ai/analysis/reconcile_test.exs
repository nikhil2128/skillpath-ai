defmodule SkillpathAi.Analysis.ReconcileTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias SkillpathAi.Analysis.Reconcile

  defp planned(skill_id, target, extra \\ %{}) do
    Map.merge(
      %{
        skill_id: skill_id,
        position: 1,
        from_level: 0,
        target_level: target,
        kind: :required,
        reason: nil,
        needed_by: [],
        effort_hours: 10
      },
      extra
    )
  end

  defp existing(id, skill_id, completed_level),
    do: %{id: id, skill_id: skill_id, completed_level: completed_level}

  test "a brand new plan is all inserts" do
    assert [
             {:insert, %{skill_id: 1, status: :pending}},
             {:insert, %{skill_id: 2, status: :pending}}
           ] =
             Reconcile.run([], [planned(1, 2), planned(2, 3)])
  end

  test "an unchanged pending step is refreshed and stays pending" do
    assert [{:update, :a, %{status: :pending, position: 5}}] =
             Reconcile.run([existing(:a, 1, nil)], [planned(1, 2, %{position: 5})])
  end

  test "a completed step stays completed while the target is not above what was completed" do
    assert [{:update, :a, %{status: :completed}}] =
             Reconcile.run([existing(:a, 1, 2)], [planned(1, 2)])

    assert [{:update, :a, %{status: :completed}}] =
             Reconcile.run([existing(:a, 1, 3)], [planned(1, 2)])
  end

  test "a raised target re-opens a completed step" do
    assert [{:update, :a, %{status: :pending, target_level: 4}}] =
             Reconcile.run([existing(:a, 1, 2)], [planned(1, 4)])
  end

  test "steps that left the plan are deleted if never completed, archived otherwise" do
    assert [{:delete, :a}, {:update, :b, %{status: :archived}}] =
             Reconcile.run([existing(:a, 1, nil), existing(:b, 2, 3)], [])
  end

  test "an archived step that returns to the plan is restored" do
    assert [{:update, :a, %{status: :completed}}] =
             Reconcile.run([existing(:a, 1, 2)], [planned(1, 2)])
  end

  test "each existing step appears at most once in the actions" do
    actions =
      Reconcile.run(
        [existing(:a, 1, 1), existing(:b, 2, nil), existing(:c, 3, 4)],
        [planned(1, 3), planned(4, 1)]
      )

    ids = for {:update, id, _} <- actions, do: id
    deletes = for {:delete, id} <- actions, do: id
    assert Enum.sort(ids ++ deletes) == [:a, :b, :c]
  end

  property "completed progress is never lost" do
    check all(
            picked <- list_of(boolean(), length: 12),
            skills =
              Enum.flat_map(Enum.zip(picked, 1..12), fn {keep, id} ->
                if keep, do: [id], else: []
              end),
            completed <- list_of(one_of([constant(nil), integer(1..4)]), length: length(skills)),
            keep <- list_of(boolean(), length: length(skills)),
            targets <- list_of(integer(1..4), length: length(skills))
          ) do
      existing_steps =
        for {{s, c}, i} <- Enum.with_index(Enum.zip(skills, completed)), do: existing(i, s, c)

      plan = for {s, k, t} <- Enum.zip([skills, keep, targets]), k, do: planned(s, t)

      actions = Reconcile.run(existing_steps, plan)

      for %{id: id, skill_id: s, completed_level: c} <- existing_steps, is_integer(c) do
        # Every previously completed step survives: either updated (completed, reopened or archived), never deleted.
        refute {:delete, id} in actions

        case Enum.find(plan, &(&1.skill_id == s)) do
          nil ->
            assert {:update, id, %{status: :archived}} in actions

          %{target_level: t} when c >= t ->
            assert {:update, id,
                    Map.put(Enum.find(plan, &(&1.skill_id == s)), :status, :completed)} in actions

          %{target_level: _} ->
            assert Enum.any?(actions, &match?({:update, ^id, %{status: :pending}}, &1))
        end
      end
    end
  end
end
