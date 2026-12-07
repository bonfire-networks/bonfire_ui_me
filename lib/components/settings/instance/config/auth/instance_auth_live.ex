defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceAuthLive do
  use Bonfire.UI.Common.Web, :stateless_component

  # its keys need `:configure`, so moderators get it read-only
  Settings.declare_instance_tab(:branding, access: [edit: :configure, read: :edit])

  prop selected_tab, :any

  @doc "The viewer may see the tab but not change it."
  prop read_only, :boolean, default: false
end
