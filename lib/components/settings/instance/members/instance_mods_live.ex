defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceModsLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:members_mods,
    name: l("Moderators"),
    parent: :members_section,
    link: "/settings/instance/mods",
    scopes: [:instance],
    order: 5,
    access: [edit: :assign]
  )

  prop selected_tab, :any
  prop scope, :any, default: nil

  Settings.declare_instance_tab(:mods, access: [edit: :assign])
end
