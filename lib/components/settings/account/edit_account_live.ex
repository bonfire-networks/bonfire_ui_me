defmodule Bonfire.UI.Me.SettingsViewsLive.EditAccountLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:you_account,
    name: l("Account"),
    parent: :you,
    link: "/settings/account",
    scopes: [:user],
    order: 2
  )

  prop selected_tab, :any
end
