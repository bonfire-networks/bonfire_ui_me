defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceLocalMembersLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:members_local,
    name: l("Members"),
    parent: :members_section,
    link: "/settings/instance/members",
    scopes: [:instance],
    order: 3,
    access: [edit: :mediate]
  )

  prop selected_tab, :any
  prop scope, :any, default: nil

  Settings.declare_instance_tab(:members, access: [edit: :mediate])
end
