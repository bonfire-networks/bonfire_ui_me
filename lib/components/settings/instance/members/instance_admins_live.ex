defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceAdminsLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:members_admins,
    name: l("Admins"),
    parent: :members_section,
    link: "/settings/instance/admins",
    scopes: [:instance],
    order: 4,
    access: [edit: :assign]
  )

  prop selected_tab, :any
  prop scope, :any, default: nil

  Settings.declare_instance_tab(:admins, access: [edit: :assign])
end
