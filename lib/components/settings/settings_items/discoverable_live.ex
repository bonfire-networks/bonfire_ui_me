defmodule Bonfire.UI.Me.SettingsViewsLive.DiscoverableLive do
  use Bonfire.UI.Common.Web, :stateless_component

  # this toggle is a row of the Safety page; its scope picks the wording
  Bonfire.Common.Settings.declare_key([Bonfire.Me.Users, :undiscoverable],
    category: :safety_discovery,
    order: 2,
    name: l("Discoverability"),
    description:
      l("Whether profiles are easily discoverable in Bonfire, the fediverse, and search engines."),
    scopes: [:user, :instance],
    component: __MODULE__
  )

  prop label, :string, default: nil
  prop scope, :any, default: nil
end
