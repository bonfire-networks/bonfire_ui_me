defmodule Bonfire.UI.Me.SettingsViewsLive.BehavioursLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop selected_tab, :any
  prop scope, :atom, default: nil

  def render(assigns) do
    if assigns[:scope] == :instance and
         Bonfire.Common.Settings.can_configure_instance?(assigns[:__context__]) != true do
      raise Bonfire.Fail, :unauthorized
    else
      assigns
      |> assign(page_title: l("Preferences"))
      |> render_sface()
    end
  end
end
