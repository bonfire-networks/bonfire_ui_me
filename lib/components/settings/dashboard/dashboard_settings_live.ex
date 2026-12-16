defmodule Bonfire.UI.Me.DashboardSettingsLive do
  @moduledoc """
  Settings for the dashboard's widgets, as the dashboard's own edit mode, always on (`Bonfire.UI.Common.SettingsWidgetsLive`). A user's own, or with `scope: :instance` the defaults for everyone who hasn't set theirs.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:content_dashboard,
    name: l("Dashboard"),
    parent: :content,
    link: "/settings/user/dashboard",
    scopes: [:user],
    order: 3
  )

  Bonfire.Common.Settings.declare_settings_category(:look_widgets,
    name: l("Widgets"),
    parent: :look,
    link: "/settings/instance/dashboard",
    scopes: [:instance],
    order: 4,
    access: [
      edit: :configure,
      read: {:any, [:toggle, :grant, :assign, :invite, :mediate, :block]}
    ]
  )

  Settings.declare_instance_tab(:dashboard,
    access: [
      edit: :configure,
      read: {:any, [:toggle, :grant, :assign, :invite, :mediate, :block]}
    ]
  )

  prop scope, :any, default: nil

  @doc "The view's `widgets_editing`, from `Bonfire.UI.Common.Widgets.LiveHandler.assign_settings_page/4`."
  prop widgets, :map, default: %{}
end
