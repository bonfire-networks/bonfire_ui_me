defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceLocalMembersLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop selected_tab, :any
  prop scope, :any, default: nil

  Settings.declare_instance_tab(:members, access: [edit: :mediate])
end
