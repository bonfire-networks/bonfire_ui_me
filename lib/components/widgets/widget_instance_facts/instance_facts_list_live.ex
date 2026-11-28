defmodule Bonfire.UI.Me.InstanceFactsListLive do
  @moduledoc "The facts people compare servers on (federation, discoverability, how to join), each with an icon; the Welcome widget's list."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "The list's DOM id, unique per page."
  prop list_id, :string, default: "welcome-facts"
end
