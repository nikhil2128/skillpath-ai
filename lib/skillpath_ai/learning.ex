defmodule SkillpathAi.Learning do
  @moduledoc """
  Orchestrates the deterministic analysis for a user's goals.

  Loads the user's requirements and profile through their own contexts (so
  scoping and authorization are enforced there) and hands plain data to the
  pure `SkillpathAi.Analysis` engine. No LLM is involved.
  """

  alias SkillpathAi.Accounts.Scope
  alias SkillpathAi.Analysis.Gap
  alias SkillpathAi.Goals
  alias SkillpathAi.Goals.Goal
  alias SkillpathAi.Profiles
  alias SkillpathAi.Skills

  @doc """
  The gap report for one of the user's goals, using the current profile.

  Raises if the goal belongs to another user.
  """
  @spec gap_report(Scope.t(), Goal.t()) :: {:ok, Gap.Report.t()} | {:error, Gap.error()}
  def gap_report(%Scope{} = scope, %Goal{} = goal) do
    requirements = Goals.requirements(scope, goal)
    profile = Profiles.levels_by_skill(scope)
    Gap.analyze(Skills.graph(), requirements, profile)
  end
end
