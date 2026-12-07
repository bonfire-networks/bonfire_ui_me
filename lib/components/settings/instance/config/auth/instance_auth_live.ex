defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceAuthLive do
  use Bonfire.UI.Common.Web, :stateless_component

  # the access the `:branding` category's keys gave this tab before they moved to `:identity`
  Settings.declare_instance_tab(:branding, access: [edit: {:any, [:configure, :edit]}])

  prop selected_tab, :any
end
