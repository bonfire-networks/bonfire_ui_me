defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceRemoteUsersLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop selected_tab, :any
  prop scope, :any, default: nil

  Settings.declare_instance_tab(:remote_users, access: [edit: :mediate])
end
