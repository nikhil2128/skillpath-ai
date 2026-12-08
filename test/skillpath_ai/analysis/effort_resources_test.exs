defmodule SkillpathAi.Analysis.EffortResourcesTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias SkillpathAi.Analysis.{Effort, Resources}

  describe "Effort.hours/2" do
    test "sums the cost of each level climbed" do
      assert Effort.hours(0, 1) == 20
      assert Effort.hours(1, 3) == 40 + 80
      assert Effort.hours(0, 4) == 20 + 40 + 80 + 120
    end

    test "is zero when there is nothing to climb" do
      assert Effort.hours(3, 3) == 0
      assert Effort.hours(4, 2) == 0
    end

    property "is additive across split steps and never negative" do
      check all(a <- integer(0..4), b <- integer(a..4), c <- integer(b..4)) do
        assert Effort.hours(a, c) == Effort.hours(a, b) + Effort.hours(b, c)
        assert Effort.hours(a, b) >= 0
      end
    end
  end

  describe "Resources.links/1" do
    test "builds encoded search links" do
      links = Resources.links("C++ & .NET")
      assert [%{label: _, url: _} | _] = links
      assert length(links) == 3

      for %{url: url} <- links do
        assert String.starts_with?(url, "https://")
        refute url =~ " "
        refute url =~ "&NET"
      end

      assert Enum.any?(links, &(&1.url =~ "C%2B%2B"))
    end

    test "is deterministic" do
      assert Resources.links("Elixir") == Resources.links("Elixir")
    end
  end
end
