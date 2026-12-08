defmodule SkillpathAi.Analysis.Resources do
  @moduledoc """
  Deterministic learning-resource links (decision D6).

  `skills.json` contains no resources, and AI-invented URLs cannot be trusted,
  so these are plain search links built from the skill name. They are
  generic by design.
  """

  @type link :: %{label: String.t(), url: String.t()}

  @doc "Search links for learning a skill by name."
  @spec links(String.t()) :: [link()]
  def links(name) when is_binary(name) do
    [
      %{label: "Search the web", url: "https://www.google.com/search?q=" <> q("learn #{name}")},
      %{
        label: "Official documentation",
        url: "https://www.google.com/search?q=" <> q("#{name} official documentation")
      },
      %{
        label: "Video tutorials",
        url: "https://www.youtube.com/results?search_query=" <> q("#{name} tutorial")
      }
    ]
  end

  defp q(text), do: URI.encode_www_form(text)
end
