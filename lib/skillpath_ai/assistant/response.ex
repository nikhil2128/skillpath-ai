defmodule SkillpathAi.Assistant.Response do
  @moduledoc """
  Validates the provider's structured answer before anything is shown or stored.

  Rejects (so the caller falls back to deterministic guidance) anything that is
  not a JSON object with a sensible `answer`, or whose `next_skill` is not one
  of the context's `eligible_next` skills: the AI can never recommend a skill
  the dependency graph says is not ready to learn.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @max_answer 3_000

  @primary_key false
  embedded_schema do
    field :answer, :string
    field :next_skill, :string
  end

  @doc "Parses raw provider text. Returns `{:ok, %{answer:, next_skill:}}` or `{:error, reason}`."
  @spec parse(String.t(), %{eligible_next: [String.t()]}) :: {:ok, map()} | {:error, term()}
  def parse(raw, %{eligible_next: eligible}) when is_binary(raw) do
    with {:ok, map} <- decode(raw),
         {:ok, response} <- validate(map, eligible) do
      {:ok, %{answer: response.answer, next_skill: response.next_skill}}
    end
  end

  def parse(_raw, _context), do: {:error, :invalid_response}

  defp decode(raw) do
    json = raw |> String.trim() |> strip_fence() |> extract_object()

    case json && Jason.decode(json) do
      {:ok, %{} = map} -> {:ok, map}
      _ -> {:error, :invalid_response}
    end
  end

  defp strip_fence("```" <> rest) do
    rest
    |> String.replace(~r/^[a-zA-Z]*\s*/, "", global: false)
    |> String.replace(~r/```\s*$/, "")
  end

  defp strip_fence(text), do: text

  # Tolerate a short preamble; take the outermost {...}.
  defp extract_object(text) do
    with [start | _] <- :binary.matches(text, "{") |> Enum.map(&elem(&1, 0)),
         [_ | _] = ends <- :binary.matches(text, "}") |> Enum.map(&elem(&1, 0)) do
      binary_part(text, start, List.last(ends) - start + 1)
    else
      _ -> nil
    end
  end

  defp validate(map, eligible) do
    changeset =
      %__MODULE__{}
      |> cast(map, [:answer, :next_skill])
      |> update_change(:answer, &String.trim/1)
      |> update_change(:next_skill, &blank_to_nil/1)
      |> validate_required([:answer])
      |> validate_length(:answer, min: 1, max: @max_answer)
      |> validate_next_skill(eligible)

    if changeset.valid?,
      do: {:ok, apply_changes(changeset)},
      else: {:error, {:invalid, errors(changeset)}}
  end

  defp validate_next_skill(changeset, eligible) do
    validate_change(changeset, :next_skill, fn :next_skill, skill ->
      if skill in eligible, do: [], else: [next_skill: "is not ready to learn"]
    end)
  end

  defp blank_to_nil(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp errors(changeset), do: Keyword.keys(changeset.errors)
end
