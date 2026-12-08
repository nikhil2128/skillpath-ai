defmodule SkillpathAi.Analysis.GraphTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias SkillpathAi.Analysis.Graph

  defp skill(id, name, parent_id), do: %{id: id, name: name, parent_id: parent_id}

  defp sample do
    Graph.new!([
      skill(3, "Next.js", 2),
      skill(1, "JavaScript", nil),
      skill(2, "Node.js", 1),
      skill(4, "React.js", 1),
      skill(5, "SQL", nil)
    ])
  end

  describe "new/1" do
    test "builds a graph and computes depths" do
      graph = sample()
      assert Graph.size(graph) == 5
      assert Graph.depth(graph, 1) == {:ok, 0}
      assert Graph.depth(graph, 3) == {:ok, 2}
      assert Graph.depth(graph, 99) == :error
    end

    test "accepts string keys as decoded from JSON" do
      assert {:ok, graph} = Graph.new([%{"id" => 1, "name" => "A", "parent_id" => nil}])
      assert Graph.member?(graph, 1)
    end

    test "accepts an empty list" do
      assert {:ok, graph} = Graph.new([])
      assert Graph.topological_order(graph) == []
    end

    test "rejects duplicate ids" do
      assert {:error, {:duplicate_id, 1}} = Graph.new([skill(1, "A", nil), skill(1, "B", nil)])
    end

    test "rejects dangling parents" do
      assert {:error, {:dangling_parent, 2, 9}} = Graph.new([skill(2, "A", 9)])
    end

    test "rejects cycles" do
      assert {:error, {:cycle, [1, 2]}} = Graph.new([skill(1, "A", 2), skill(2, "B", 1)])
    end

    test "rejects a skill that is its own parent" do
      assert {:error, {:cycle, [1]}} = Graph.new([skill(1, "A", 1)])
    end

    test "a cycle does not hide behind valid nodes" do
      assert {:error, {:cycle, [2, 3]}} =
               Graph.new([skill(1, "Root", nil), skill(2, "A", 3), skill(3, "B", 2)])
    end

    test "rejects malformed entries" do
      assert {:error, :invalid_skill} = Graph.new([%{id: "1", name: "A", parent_id: nil}])
      assert {:error, :invalid_skill} = Graph.new([%{id: 1, name: "A"}])
    end
  end

  describe "queries" do
    test "parent/2" do
      graph = sample()
      assert %{id: 2} = Graph.parent(graph, 3)
      assert Graph.parent(graph, 1) == nil
      assert Graph.parent(graph, 99) == nil
    end

    test "path/2 lists names from the root down" do
      graph = sample()
      assert Graph.path(graph, 3) == ["JavaScript", "Node.js", "Next.js"]
      assert Graph.path(graph, 1) == ["JavaScript"]
      assert Graph.path(graph, 99) == []
    end

    test "ancestors/2 are nearest first" do
      graph = sample()
      assert Graph.ancestors(graph, 3) == [2, 1]
      assert Graph.ancestors(graph, 1) == []
      assert Graph.ancestors(graph, 99) == []
    end

    test "descendants/2 are in topological order" do
      graph = sample()
      assert Graph.descendants(graph, 1) == [2, 4, 3]
      assert Graph.descendants(graph, 3) == []
    end
  end

  describe "topological_order/1" do
    test "puts prerequisites first, ties broken by depth then name" do
      assert Graph.topological_order(sample()) == [1, 5, 2, 4, 3]
    end

    test "sort_topologically/2 orders a subset using the whole graph" do
      graph = sample()
      # Node.js (2) is omitted: Next.js (3) must still come after JavaScript (1).
      assert Graph.sort_topologically([3, 1], graph) == [1, 3]
      assert Graph.sort_topologically([3, 99, 4], graph) == [4, 3]
    end
  end

  # Random forests: each node's parent is either nil or an earlier node.
  defp forest do
    gen all(parents <- list_of(one_of([constant(nil), integer(0..1000)]), max_length: 25)) do
      parents
      |> Enum.with_index(1)
      |> Enum.map(fn {raw, id} ->
        parent_id = if raw == nil or id == 1, do: nil, else: rem(raw, id - 1) + 1
        skill(id, "skill-#{rem(id * 7, 5)}-#{id}", parent_id)
      end)
    end
  end

  describe "properties" do
    property "every skill appears once, after all of its ancestors" do
      check all(skills <- forest()) do
        graph = Graph.new!(skills)
        order = Graph.topological_order(graph)
        position = order |> Enum.with_index() |> Map.new()

        assert Enum.sort(order) == Enum.sort(Enum.map(skills, & &1.id))

        for %{id: id} <- skills, ancestor <- Graph.ancestors(graph, id) do
          assert position[ancestor] < position[id]
        end
      end
    end

    property "the result does not depend on input ordering" do
      check all(skills <- forest(), seed <- integer()) do
        shuffled = Enum.sort_by(skills, &:erlang.phash2({&1.id, seed}))

        assert Graph.topological_order(Graph.new!(skills)) ==
                 Graph.topological_order(Graph.new!(shuffled))
      end
    end

    property "descendants are the inverse of ancestors" do
      check all(skills <- forest()) do
        graph = Graph.new!(skills)

        for %{id: id} <- skills, d <- Graph.descendants(graph, id) do
          assert id in Graph.ancestors(graph, d)
        end
      end
    end

    property "sort_topologically keeps exactly the requested known ids" do
      check all(skills <- forest(), picks <- list_of(integer(1..30), max_length: 10)) do
        graph = Graph.new!(skills)
        sorted = Graph.sort_topologically(picks, graph)
        expected = picks |> Enum.filter(&Graph.member?(graph, &1)) |> Enum.uniq() |> Enum.sort()
        assert Enum.sort(sorted) == expected
      end
    end
  end
end
