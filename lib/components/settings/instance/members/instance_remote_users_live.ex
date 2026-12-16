defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceRemoteUsersLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:federation_remote_users,
    name: l("Known remote users"),
    parent: :federation,
    link: "/settings/instance/remote_users",
    scopes: [:instance],
    order: 3,
    access: [edit: :mediate]
  )

  prop selected_tab, :any
  prop scope, :any, default: nil

  Settings.declare_instance_tab(:remote_users, access: [edit: :mediate])
end
