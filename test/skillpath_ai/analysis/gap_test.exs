defmodule SkillpathAi.Analysis.GapTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias SkillpathAi.Analysis.{Gap, Graph}
  alias SkillpathAi.Analysis.Gap.Item
  alias SkillpathAi.Skills.Importer

  # Real taxonomy ids.
  @javascript 7
  @node 33
  @next 113
  @typescript 26
  @angular 181
  @postgres 14
  @sql 92

  setup_all do
    %{graph: Graph.new!(Importer.source())}
  end

  defp req(level, reason \\ nil), do: %{level: level, reason: reason}

  defp analyze!(graph, requirements, profile, opts \\ []) do
    {:ok, report} = Gap.analyze(graph, requirements, profile, opts)
    report
  end

  defp by_id(report, id), do: Enum.find(report.items, &(&1.skill_id == id))

  describe "explicit requirements" do
    test "a missing skill has the full gap", %{graph: g} do
      report = analyze!(g, %{@sql => req(3, "Data access")}, %{})

      assert [
               %Item{
                 skill_id: @sql,
                 gap: 3,
                 status: :missing,
                 kind: :required,
                 reason: "Data access"
               }
             ] =
               report.items
    end

    test "an explicit level 0 behaves like an absent entry", %{graph: g} do
      a = analyze!(g, %{@sql => req(2)}, %{})
      b = analyze!(g, %{@sql => req(2)}, %{@sql => 0})
      assert a == b
    end

    test "insufficient, satisfied and exceeded", %{graph: g} do
      reqs = %{@sql => req(3), @postgres => req(2), @javascript => req(2)}
      report = analyze!(g, reqs, %{@sql => 1, @postgres => 2, @javascript => 4})

      assert %{status: :insufficient, gap: 2, current_level: 1} = by_id(report, @sql)
      assert %{status: :satisfied, gap: 0} = by_id(report, @postgres)
      assert %{status: :satisfied, gap: 0, current_level: 4} = by_id(report, @javascript)
    end

    test "empty requirements give an empty report", %{graph: g} do
      assert %Gap.Report{items: [], summary: %{required: 0, gaps: 0, total_gap_levels: 0}} =
               analyze!(g, %{}, %{@sql => 3})
    end
  end

  describe "implied prerequisites (D2, D10)" do
    test "an unsatisfied skill implies all of its ancestors at level 1, prerequisites first", %{
      graph: g
    } do
      report = analyze!(g, %{@next => req(3, "Full-stack React")}, %{})

      assert [
               %{
                 skill_id: @javascript,
                 kind: :prerequisite,
                 required_level: 1,
                 gap: 1,
                 needed_by: [@next]
               },
               %{
                 skill_id: @node,
                 kind: :prerequisite,
                 required_level: 1,
                 gap: 1,
                 needed_by: [@next]
               },
               %{
                 skill_id: @next,
                 kind: :required,
                 required_level: 3,
                 gap: 3,
                 reason: "Full-stack React"
               }
             ] = report.items

      assert report.summary == %{
               required: 1,
               satisfied: 0,
               gaps: 3,
               prerequisite_gaps: 2,
               total_gap_levels: 5
             }
    end

    test "prerequisites already at Beginner are shown as satisfied, not as gaps", %{graph: g} do
      report = analyze!(g, %{@next => req(3)}, %{@javascript => 1, @node => 2})

      assert %{status: :satisfied, gap: 0, kind: :prerequisite} = by_id(report, @javascript)
      assert %{status: :satisfied, gap: 0, kind: :prerequisite} = by_id(report, @node)
      assert Enum.map(Gap.gaps(report), & &1.skill_id) == [@next]
      assert report.summary.prerequisite_gaps == 0
    end

    test "a prerequisite rated 0 still counts as missing", %{graph: g} do
      report = analyze!(g, %{@next => req(2)}, %{@node => 0, @javascript => 3})
      assert %{status: :missing, gap: 1} = by_id(report, @node)
    end

    test "demonstrated competence: a satisfied skill does not imply its ancestors", %{graph: g} do
      report = analyze!(g, %{@next => req(3)}, %{@next => 3})

      assert [%Item{skill_id: @next, status: :satisfied}] = report.items
      assert report.summary.gaps == 0
    end

    test "exceeding the requirement also counts as demonstrated competence", %{graph: g} do
      report = analyze!(g, %{@next => req(2)}, %{@next => 4})
      assert [%Item{skill_id: @next, gap: 0}] = report.items
    end

    test "known limitation: a strong descendant does not excuse a missing ancestor when the dependent has a gap",
         %{graph: g} do
      # Node.js is Advanced but JavaScript was never rated, and Next.js is still open:
      # JavaScript is implied because Next.js has a gap (rule 3).
      report = analyze!(g, %{@next => req(3)}, %{@node => 3})
      assert %{status: :missing, gap: 1} = by_id(report, @javascript)
    end

    test "explicit and implied merge: explicit reason kept, dependents recorded", %{graph: g} do
      reqs = %{@node => req(3, "Core runtime"), @next => req(2)}
      report = analyze!(g, reqs, %{})

      node = by_id(report, @node)
      assert node.kind == :required
      assert node.reason == "Core runtime"
      assert node.required_level == 3
      assert node.needed_by == [@next]
    end

    test "an implied level never lowers an explicit one, and can raise it", %{graph: g} do
      low = analyze!(g, %{@node => req(1), @next => req(2)}, %{}, prereq_min_level: 2)
      assert by_id(low, @node).required_level == 2

      high = analyze!(g, %{@node => req(4), @next => req(2)}, %{}, prereq_min_level: 2)
      assert by_id(high, @node).required_level == 4
    end

    test "prereq_min_level is configurable", %{graph: g} do
      report =
        analyze!(g, %{@next => req(3)}, %{@javascript => 1, @node => 1}, prereq_min_level: 2)

      assert %{gap: 1, status: :insufficient} = by_id(report, @javascript)
      assert %{gap: 1, status: :insufficient} = by_id(report, @node)
    end

    test "several dependents of one prerequisite are all recorded in learning order", %{graph: g} do
      reqs = %{@next => req(2), @angular => req(2), @typescript => req(1)}
      report = analyze!(g, reqs, %{})

      # Angular's parent is TypeScript, whose parent is JavaScript; Next.js goes via Node.js.
      assert by_id(report, @javascript).needed_by == [@typescript, @angular, @next]
      assert by_id(report, @typescript).needed_by == [@angular]
    end
  end

  describe "ordering" do
    test "items follow the graph's topological order", %{graph: g} do
      reqs = %{@next => req(3), @postgres => req(2), @angular => req(2)}
      report = analyze!(g, reqs, %{})
      ids = Enum.map(report.items, & &1.skill_id)

      assert ids == Graph.sort_topologically(ids, g)

      for item <- report.items, ancestor <- Graph.ancestors(g, item.skill_id), ancestor in ids do
        assert Enum.find_index(ids, &(&1 == ancestor)) <
                 Enum.find_index(ids, &(&1 == item.skill_id))
      end
    end

    test "is deterministic across runs", %{graph: g} do
      reqs = %{@next => req(3), @postgres => req(2)}
      profile = %{@sql => 1}
      assert analyze!(g, reqs, profile) == analyze!(g, reqs, profile)
    end
  end

  describe "validation" do
    test "unknown skills are rejected", %{graph: g} do
      assert {:error, {:unknown_skills, [999_998, 999_999]}} =
               Gap.analyze(g, %{999_999 => req(1), 999_998 => req(2)}, %{})
    end

    test "requirement levels must be 1..4", %{graph: g} do
      assert {:error, {:invalid_level, @sql, 0}} = Gap.analyze(g, %{@sql => req(0)}, %{})
      assert {:error, {:invalid_level, @sql, 5}} = Gap.analyze(g, %{@sql => req(5)}, %{})
      assert {:error, {:invalid_level, @sql, "2"}} = Gap.analyze(g, %{@sql => req("2")}, %{})
    end

    test "profile levels must be 0..4", %{graph: g} do
      assert {:error, {:invalid_level, @sql, 7}} = Gap.analyze(g, %{@sql => req(1)}, %{@sql => 7})
      assert {:error, {:invalid_level, @sql, -1}} = Gap.analyze(g, %{}, %{@sql => -1})
    end

    test "prereq_min_level must be 1..4", %{graph: g} do
      for bad <- [0, 5, nil, "1"] do
        assert {:error, {:invalid_option, :prereq_min_level}} =
                 Gap.analyze(g, %{@sql => req(1)}, %{}, prereq_min_level: bad)
      end
    end

    test "profile entries for skills outside the graph are ignored", %{graph: g} do
      assert {:ok, %{items: [%{current_level: 0}]}} =
               Gap.analyze(g, %{@sql => req(1)}, %{999_999 => 3})
    end
  end

  describe "properties" do
    property "report invariants hold on random graphs" do
      check all(
              %{skills: skills, requirements: reqs, profile: profile} <-
                SkillpathAi.GraphGenerators.scenario()
            ) do
        graph = Graph.new!(skills)
        {:ok, report} = Gap.analyze(graph, reqs, profile)
        ids = Enum.map(report.items, & &1.skill_id)

        # every explicit requirement is reported exactly once, nothing is duplicated
        assert ids == Enum.uniq(ids)
        assert MapSet.subset?(MapSet.new(Map.keys(reqs)), MapSet.new(ids))

        # prerequisites precede dependents
        assert ids == Graph.sort_topologically(ids, graph)

        for item <- report.items do
          current = Map.get(profile, item.skill_id, 0)
          assert item.current_level == current
          assert item.gap == max(0, item.required_level - current)
          assert item.gap in 0..4

          case item.status do
            :satisfied -> assert item.gap == 0
            :missing -> assert item.gap > 0 and current == 0
            :insufficient -> assert item.gap > 0 and current > 0
          end

          if item.kind == :required do
            assert item.required_level >= reqs[item.skill_id].level
          else
            # implied: required level is exactly the Beginner threshold,
            # and every dependent is an unsatisfied explicit requirement that has it as an ancestor
            assert item.required_level == 1
            refute Map.has_key?(reqs, item.skill_id)
            assert item.needed_by != []

            for dependent <- item.needed_by do
              assert item.skill_id in Graph.ancestors(graph, dependent)
              assert reqs[dependent].level > Map.get(profile, dependent, 0)
            end
          end
        end

        # no implied prerequisites at all unless some explicit requirement is open
        if Enum.all?(reqs, fn {id, r} -> Map.get(profile, id, 0) >= r.level end) do
          assert Enum.all?(report.items, &(&1.kind == :required))
          assert report.summary.gaps == 0
        end
      end
    end

    property "raising proficiency never increases the total gap" do
      check all(
              %{skills: skills, requirements: reqs, profile: profile} <-
                SkillpathAi.GraphGenerators.scenario(),
              id <- member_of(Enum.map(skills, & &1.id) ++ [0]),
              bump <- integer(1..4)
            ) do
        graph = Graph.new!(skills)
        raised = Map.update(profile, id, min(bump, 4), &min(&1 + bump, 4))

        {:ok, before} = Gap.analyze(graph, reqs, profile)
        {:ok, after_} = Gap.analyze(graph, reqs, raised)

        assert after_.summary.total_gap_levels <= before.summary.total_gap_levels
      end
    end

    property "the result is independent of how the graph input was ordered" do
      check all(
              %{skills: skills, requirements: reqs, profile: profile} <-
                SkillpathAi.GraphGenerators.scenario(),
              seed <- integer()
            ) do
        shuffled = Enum.sort_by(skills, &:erlang.phash2({&1.id, seed}))

        assert Gap.analyze(Graph.new!(skills), reqs, profile) ==
                 Gap.analyze(Graph.new!(shuffled), reqs, profile)
      end
    end
  end
end
