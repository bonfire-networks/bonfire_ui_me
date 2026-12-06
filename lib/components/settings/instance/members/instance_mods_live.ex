defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceModsLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop selected_tab, :any
  prop scope, :any, default: nil

  Settings.declare_instance_tab(:mods, access: [edit: :assign])
end
