defmodule SkillpathAiWeb.PageController do
  use SkillpathAiWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
