defmodule Bonfire.UI.Me.SettingsViewsLive.EditProfileLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:you_profile,
    name: l("Profile"),
    parent: :you,
    link: "/settings/user/profile",
    scopes: [:user],
    order: 1
  )

  # import Bonfire.Common.Media

  prop selected_tab, :any
end
