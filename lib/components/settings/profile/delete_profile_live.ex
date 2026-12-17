defmodule Bonfire.UI.Me.SettingsViewsLive.DeleteProfileLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:data_delete_profile,
    name: l("Delete profile"),
    parent: :your_data,
    link: "/settings/user/delete_profile",
    scopes: [:user],
    order: 5
  )

  prop selected_tab, :any
end
