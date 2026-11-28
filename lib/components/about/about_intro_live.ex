defmodule Bonfire.UI.Me.AboutIntroLive do
  @moduledoc "The community's name, tagline and description, shared by About and the guest Home."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "The page heading: `:tagline` (the instance's tagline) or `:about` (\"About <instance>\")."
  prop heading, :atom, default: :tagline, values: [:tagline, :about]
end
