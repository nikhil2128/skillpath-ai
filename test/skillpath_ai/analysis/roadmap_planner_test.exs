defmodule SkillpathAi.Analysis.RoadmapPlannerTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias SkillpathAi.Analysis.{Gap, Graph, RoadmapPlanner}
  alias SkillpathAi.Skills.Importer

  @javascript 7
  @node 33
  @next 113
  @sql 92

  setup_all do
    %{graph: Graph.new!(Importer.source())}
  end

  defp plan(graph, reqs, profile) do
    {:ok, report} = Gap.analyze(graph, reqs, profile)
    RoadmapPlanner.plan(report)
  end

  test "plans one ordered step per open gap with effort", %{graph: g} do
    reqs = %{@next => %{level: 3, reason: "UI"}}
    steps = plan(g, reqs, %{@javascript => 1})

    assert [
             %{
               skill_id: @node,
               position: 1,
               from_level: 0,
               target_level: 1,
               kind: :prerequisite,
               needed_by: [@next],
               effort_hours: 20
             },
             %{
               skill_id: @next,
               position: 2,
               from_level: 0,
               target_level: 3,
               kind: :required,
               reason: "UI",
               effort_hours: 140
             }
           ] = steps
  end

  test "satisfied skills produce no steps", %{graph: g} do
    assert plan(g, %{@sql => %{level: 2, reason: nil}}, %{@sql => 3}) == []
  end

  test "a partially known skill climbs from its current level", %{graph: g} do
    [step] = plan(g, %{@sql => %{level: 3, reason: nil}}, %{@sql => 1})
    assert {step.from_level, step.target_level, step.effort_hours} == {1, 3, 120}
  end

  test "prerequisites precede dependents even when an intermediate ancestor is satisfied", %{
    graph: g
  } do
    # Node.js (between JavaScript and Next.js) is met; JavaScript is not rated.
    steps = plan(g, %{@next => %{level: 2, reason: nil}}, %{@node => 1})
    ids = Enum.map(steps, & &1.skill_id)
    assert ids == [@javascript, @next]
  end

  property "positions are 1..n and prerequisites come first" do
    check all(
            %{skills: skills, requirements: reqs, profile: profile} <-
              SkillpathAi.GraphGenerators.scenario()
          ) do
      graph = Graph.new!(skills)
      steps = plan(graph, reqs, profile)
      ids = Enum.map(steps, & &1.skill_id)

      assert Enum.map(steps, & &1.position) == Enum.to_list(1..length(steps)//1)
      assert ids == Graph.sort_topologically(ids, graph)
      assert Enum.all?(steps, &(&1.target_level > &1.from_level and &1.effort_hours > 0))
    end
  end
end
