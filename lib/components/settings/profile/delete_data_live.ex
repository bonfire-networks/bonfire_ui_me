defmodule Bonfire.UI.Me.SettingsViewsLive.DeleteDataLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:data_delete_some,
    name: l("Delete some of my data"),
    parent: :your_data,
    link: "/settings/user/delete_data",
    scopes: [:user],
    order: 3
  )

  prop selected_tab, :any
end
