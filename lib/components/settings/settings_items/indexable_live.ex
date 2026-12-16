defmodule Bonfire.UI.Me.SettingsViewsLive.IndexableLive do
  use Bonfire.UI.Common.Web, :stateless_component

  # this toggle is a row of the Safety page; its scope picks the wording
  Bonfire.Common.Settings.declare_key([Bonfire.Search.Indexer, :modularity],
    category: :safety_discovery,
    order: 3,
    name: l("Search indexing"),
    description:
      l("Whether new content appears in search engines, in Bonfire, the fediverse, and the web."),
    scopes: [:user, :instance],
    component: __MODULE__
  )

  prop label, :string, default: nil
  prop scope, :any, default: nil
end
