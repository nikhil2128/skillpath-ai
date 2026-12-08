defmodule SkillpathAi.Assistant.ResponseTest do
  use ExUnit.Case, async: true

  alias SkillpathAi.Assistant.Response

  @context %{eligible_next: ["Node.js", "SQL"]}

  defp parse(raw), do: Response.parse(raw, @context)

  test "accepts a plain JSON object" do
    assert {:ok, %{answer: "Learn Node.js.", next_skill: "Node.js"}} =
             parse(~s({"answer": "  Learn Node.js. ", "next_skill": "Node.js"}))
  end

  test "next_skill may be null, missing or blank" do
    assert {:ok, %{next_skill: nil}} = parse(~s({"answer": "Hi", "next_skill": null}))
    assert {:ok, %{next_skill: nil}} = parse(~s({"answer": "Hi"}))
    assert {:ok, %{next_skill: nil}} = parse(~s({"answer": "Hi", "next_skill": "  "}))
  end

  test "tolerates code fences and a short preamble" do
    assert {:ok, %{answer: "Hi"}} = parse("```json\n{\"answer\": \"Hi\"}\n```")
    assert {:ok, %{answer: "Hi"}} = parse("Sure! {\"answer\": \"Hi\"} Hope that helps.")
  end

  test "rejects a next_skill that is not ready to learn" do
    assert {:error, {:invalid, [:next_skill]}} =
             parse(~s({"answer": "Hi", "next_skill": "Kubernetes"}))

    assert {:error, {:invalid, [:next_skill]}} =
             parse(~s({"answer": "Hi", "next_skill": "node.js"}))
  end

  test "rejects missing, empty, oversized or non-string answers" do
    assert {:error, {:invalid, [:answer]}} = parse(~s({"next_skill": null}))
    assert {:error, {:invalid, [:answer]}} = parse(~s({"answer": "   "}))

    assert {:error, {:invalid, [:answer]}} =
             parse(~s({"answer": #{inspect(String.duplicate("a", 3001))}}))

    assert {:error, {:invalid, [:answer]}} = parse(~s({"answer": 42}))
    assert {:error, {:invalid, [:answer]}} = parse(~s({"answer": ["x"]}))
  end

  test "rejects malformed or non-object output" do
    for raw <- [
          "",
          "no json here",
          "{not json}",
          "[1, 2]",
          ~s("just a string"),
          "{\"answer\": \"cut off"
        ] do
      assert {:error, :invalid_response} = parse(raw)
    end

    assert {:error, :invalid_response} = Response.parse(nil, @context)
  end

  test "with no eligible skills any next_skill is rejected" do
    assert {:error, {:invalid, [:next_skill]}} =
             Response.parse(~s({"answer": "Hi", "next_skill": "Node.js"}), %{eligible_next: []})
  end
end
