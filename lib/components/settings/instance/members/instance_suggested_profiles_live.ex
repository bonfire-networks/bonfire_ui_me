defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceSuggestedProfilesLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:members_suggested,
    name: l("Suggested profiles"),
    parent: :members_section,
    link: "/settings/instance/suggested_profiles",
    scopes: [:instance],
    order: 6,
    access: [edit: :mediate]
  )

  prop selected_tab, :any
  prop scope, :any, default: nil

  Settings.declare_instance_tab(:suggested_profiles, access: [edit: :mediate])
end
