defmodule SkillpathAi.SkillsTest do
  use SkillpathAi.DataCase, async: false

  alias SkillpathAi.Analysis.Graph
  alias SkillpathAi.Skills
  alias SkillpathAi.Skills.{Importer, Skill}

  setup do
    Skills.clear_graph_cache()
    on_exit(&Skills.clear_graph_cache/0)
  end

  describe "skills.json data integrity" do
    test "is a valid taxonomy" do
      source = Importer.source()
      assert length(source) == 100
      assert {:ok, graph} = Graph.new(source)
      assert Graph.size(graph) == 100
    end

    test "has the expected hierarchy for known skills" do
      graph = Graph.new!(Importer.source())
      id = fn name -> Enum.find(Importer.source(), &(&1["name"] == name))["id"] end

      assert Graph.ancestors(graph, id.("Next.js")) == [id.("Node.js"), id.("JavaScript")]
      assert Graph.ancestors(graph, id.("Microsoft Power BI")) |> length() == 2
    end
  end

  describe "import_taxonomy/0" do
    test "imports every skill with its parent and depth" do
      assert {:ok, 100} = Skills.import_taxonomy()
      assert Repo.aggregate(Skill, :count) == 100

      next = Repo.get_by!(Skill, name: "Next.js")
      node = Repo.get_by!(Skill, name: "Node.js")
      assert next.parent_id == node.id
      assert next.depth == 2
      assert Repo.get_by!(Skill, name: "JavaScript").depth == 0
    end

    test "is idempotent" do
      assert {:ok, 100} = Skills.import_taxonomy()
      assert {:ok, 100} = Skills.import_taxonomy()
      assert Repo.aggregate(Skill, :count) == 100
    end

    test "updates changed rows instead of duplicating them" do
      assert {:ok, 1} =
               Importer.import_taxonomy([%{"id" => 1, "name" => "A", "parent_id" => nil}])

      assert {:ok, 2} =
               Importer.import_taxonomy([
                 %{"id" => 1, "name" => "A renamed", "parent_id" => nil},
                 %{"id" => 2, "name" => "B", "parent_id" => 1}
               ])

      assert Repo.get!(Skill, 1).name == "A renamed"
      assert Repo.aggregate(Skill, :count) == 2
    end

    test "rejects an invalid taxonomy without writing anything" do
      assert {:error, {:cycle, [1, 2]}} =
               Importer.import_taxonomy([
                 %{"id" => 1, "name" => "A", "parent_id" => 2},
                 %{"id" => 2, "name" => "B", "parent_id" => 1}
               ])

      assert Repo.aggregate(Skill, :count) == 0
    end
  end

  describe "graph/0" do
    test "is built from the database and matches the source" do
      {:ok, _} = Skills.import_taxonomy()
      graph = Skills.graph()
      assert Graph.size(graph) == 100

      assert Graph.topological_order(graph) ==
               Graph.topological_order(Graph.new!(Importer.source()))
    end

    test "list_skills/0 and get_skill/1" do
      {:ok, _} = Skills.import_taxonomy()
      assert length(Skills.list_skills()) == 100
      assert %Skill{name: "JavaScript"} = Skills.get_skill(7)
      assert Skills.get_skill(999_999) == nil
    end
  end
end
