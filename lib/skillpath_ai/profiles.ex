defmodule SkillpathAi.Profiles do
  @moduledoc """
  A user's skill profile: which taxonomy skills they have and at what level.

  Every function takes the authenticated `%Scope{}` first and filters by
  `scope.user.id`. Client-supplied ids are only ever lookup keys inside that
  filter, so one user can never read or change another user's entries.
  """

  import Ecto.Query, warn: false

  alias SkillpathAi.Accounts.Scope
  alias SkillpathAi.Profiles.UserSkill
  alias SkillpathAi.Repo

  @doc "The user's entries with their skill preloaded (single query), ordered by skill name."
  @spec list_user_skills(Scope.t()) :: [UserSkill.t()]
  def list_user_skills(%Scope{user: user}) do
    Repo.all(
      from us in UserSkill,
        join: s in assoc(us, :skill),
        where: us.user_id == ^user.id,
        order_by: [asc: s.name, asc: s.id],
        preload: [skill: s]
    )
  end

  @doc "Returns `%{skill_id => level}`, the input the gap engine needs."
  @spec levels_by_skill(Scope.t()) :: %{integer() => 0..4}
  def levels_by_skill(%Scope{user: user}) do
    from(us in UserSkill, where: us.user_id == ^user.id, select: {us.skill_id, us.level})
    |> Repo.all()
    |> Map.new()
  end

  @doc "Number of skills in the user's profile."
  @spec count_user_skills(Scope.t()) :: non_neg_integer()
  def count_user_skills(%Scope{user: user}) do
    Repo.aggregate(from(us in UserSkill, where: us.user_id == ^user.id), :count)
  end

  @doc """
  Sets the user's level for a skill, creating the entry if needed.

  Used for the explicit "update my skills?" confirmation after completing a
  learning step (decision D3). Never lowers an existing level.
  """
  @spec raise_level(Scope.t(), integer(), 1..4) ::
          {:ok, UserSkill.t()} | {:error, Ecto.Changeset.t()}
  def raise_level(%Scope{user: user} = scope, skill_id, level) when is_integer(skill_id) do
    case Repo.one(
           from us in UserSkill, where: us.user_id == ^user.id and us.skill_id == ^skill_id
         ) do
      nil ->
        create_user_skill(scope, %{skill_id: skill_id, level: level})

      %UserSkill{level: current} = user_skill when current < level ->
        update_user_skill(scope, user_skill, %{level: level})

      %UserSkill{} = user_skill ->
        {:ok, user_skill}
    end
  end

  @doc "Fetches one of the user's entries, or `nil` (also for malformed or foreign ids)."
  @spec get_user_skill(Scope.t(), term()) :: UserSkill.t() | nil
  def get_user_skill(%Scope{user: user}, id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id) do
      Repo.one(
        from us in UserSkill,
          where: us.id == ^uuid and us.user_id == ^user.id,
          preload: [:skill]
      )
    else
      :error -> nil
    end
  end

  @doc "Adds a skill to the user's profile."
  @spec create_user_skill(Scope.t(), map()) ::
          {:ok, UserSkill.t()} | {:error, Ecto.Changeset.t()}
  def create_user_skill(%Scope{user: user}, attrs) do
    %UserSkill{user_id: user.id}
    |> UserSkill.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Updates the user's own entry. Raises if the entry belongs to someone else."
  @spec update_user_skill(Scope.t(), UserSkill.t(), map()) ::
          {:ok, UserSkill.t()} | {:error, Ecto.Changeset.t()}
  def update_user_skill(%Scope{} = scope, %UserSkill{} = user_skill, attrs) do
    true = owned_by?(scope, user_skill)

    user_skill
    |> UserSkill.update_changeset(attrs)
    |> Repo.update()
  end

  @doc "Removes the user's own entry. Raises if the entry belongs to someone else."
  @spec delete_user_skill(Scope.t(), UserSkill.t()) :: {:ok, UserSkill.t()}
  def delete_user_skill(%Scope{} = scope, %UserSkill{} = user_skill) do
    true = owned_by?(scope, user_skill)
    Repo.delete(user_skill)
  end

  @doc "Changeset for forms. Pass `:create` or `:update` as the action kind."
  @spec change_user_skill(Scope.t(), UserSkill.t(), map(), :create | :update) ::
          Ecto.Changeset.t()
  def change_user_skill(
        %Scope{} = scope,
        %UserSkill{} = user_skill,
        attrs \\ %{},
        kind \\ :update
      ) do
    true = owned_by?(scope, user_skill) or is_nil(user_skill.id)

    case kind do
      :create -> UserSkill.create_changeset(user_skill, attrs)
      :update -> UserSkill.update_changeset(user_skill, attrs)
    end
  end

  defp owned_by?(%Scope{user: user}, %UserSkill{user_id: user_id}), do: user.id == user_id
end
