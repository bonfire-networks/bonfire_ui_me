defmodule Bonfire.UI.Me.SidebarSettingsNavLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop page, :string, default: nil
  prop selected_tab, :any, default: nil
  prop id, :string, default: nil
  prop showing_within, :atom, default: :settings

  data nav_items, :list, default: []
  data searching, :boolean, default: false
  data search_term, :string, default: ""

  declare_nav_component("Links to sections of settings")
  # exclude_from_nav: true

  def render(assigns) do
    assigns
    |> update(:id, fn
      nil -> assigns[:__context__][:current_params]["id"]
      id -> id
    end)
    |> assign(Bonfire.UI.Me.SettingsSearchLive.nav_assigns(assigns[:__context__]))
    |> then(fn assigns ->
      assign(
        assigns,
        :nav_items,
        Bonfire.UI.Me.SettingsViewLive.nav_items(:user, assigns[:__context__])
      )
    end)
    # |> debug()
    |> render_sface()
  end
end
