defmodule SkillpathAi.Assistant.GuardTest do
  use ExUnit.Case, async: false

  alias SkillpathAi.Assistant.Guard

  setup do
    Guard.reset()
    on_exit(&Guard.reset/0)
  end

  describe "hit/5" do
    test "allows up to the limit then refuses with a retry delay" do
      for _ <- 1..3, do: assert(:ok = Guard.hit(:t, "u1", 3, 60, now: 1_000))
      assert {:error, {:rate_limited, retry}} = Guard.hit(:t, "u1", 3, 60, now: 1_010)
      # window 16 spans 960..1019 => 1020 - 1010 = 10s left
      assert retry == 10
    end

    test "counts per key and per bucket separately" do
      assert :ok = Guard.hit(:t, "u1", 1, 60, now: 100)
      assert {:error, _} = Guard.hit(:t, "u1", 1, 60, now: 100)
      assert :ok = Guard.hit(:t, "u2", 1, 60, now: 100)
      assert :ok = Guard.hit(:other, "u1", 1, 60, now: 100)
    end

    test "a new window starts fresh" do
      assert :ok = Guard.hit(:t, "u1", 1, 60, now: 100)
      assert {:error, _} = Guard.hit(:t, "u1", 1, 60, now: 110)
      assert :ok = Guard.hit(:t, "u1", 1, 60, now: 121)
    end

    test "is atomic under concurrency" do
      results =
        1..200
        |> Task.async_stream(fn _ -> Guard.hit(:t, "burst", 50, 3600, now: 5_000) end,
          max_concurrency: 50
        )
        |> Enum.map(fn {:ok, r} -> r end)

      assert Enum.count(results, &(&1 == :ok)) == 50
      assert Enum.count(results, &match?({:error, {:rate_limited, _}}, &1)) == 150
    end
  end

  describe "circuit breaker" do
    test "opens after the threshold of consecutive failures and closes after the cooldown" do
      refute Guard.breaker_open?(now: 1_000)
      Guard.record_failure(3, 60, now: 1_000)
      Guard.record_failure(3, 60, now: 1_000)
      refute Guard.breaker_open?(now: 1_000)
      Guard.record_failure(3, 60, now: 1_000)

      assert Guard.breaker_open?(now: 1_030)
      refute Guard.breaker_open?(now: 1_060)
    end

    test "a success resets the failure streak and closes the breaker" do
      Guard.record_failure(2, 60, now: 1_000)
      Guard.record_success()
      Guard.record_failure(2, 60, now: 1_000)
      refute Guard.breaker_open?(now: 1_000)

      Guard.record_failure(2, 60, now: 1_000)
      assert Guard.breaker_open?(now: 1_001)
      Guard.record_success()
      refute Guard.breaker_open?(now: 1_001)
    end
  end
end
