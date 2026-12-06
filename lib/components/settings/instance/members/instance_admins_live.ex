defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceAdminsLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop selected_tab, :any
  prop scope, :any, default: nil

  Settings.declare_instance_tab(:admins, access: [edit: :assign])
end
