defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceSuggestedProfilesLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop selected_tab, :any
  prop scope, :any, default: nil

  Settings.declare_instance_tab(:suggested_profiles, access: [edit: :mediate])
end
