defmodule Bonfire.UI.Me.ExtensionsSidebarSettingsNavLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop page, :string, default: nil
  prop showing_within, :atom, default: nil
  prop selected_tab, :any, default: nil
  prop id, :any, default: nil
  prop scope, :any, default: nil

  declare_nav_component("Links to sections of settings")
  # exclude_from_nav: true

  @doc """
  The extensions to link to: those with a settings module (a component or a nav), and those that declare a setting the viewer may see at the scope (`Bonfire.Common.ConfigSettingsRegistry.apps/2`), even with no settings module. Each is `{app, modules, declares?}`.
  """
  def extensions(scope, context) do
    declared =
      Bonfire.Common.ConfigSettingsRegistry.apps(scope || :user,
        current_user: current_user(context),
        current_account: current_account(context)
      )

    with_modules = Bonfire.UI.Common.SettingsModule.app_modules()

    Enum.map(with_modules, fn {app, modules} -> {app, modules, app in declared} end) ++
      for app <- declared, not Map.has_key?(with_modules, app), do: {app, [], true}
  end
end
