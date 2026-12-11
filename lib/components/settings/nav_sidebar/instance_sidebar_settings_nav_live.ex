defmodule Bonfire.UI.Me.InstanceSidebarSettingsNavLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop selected_tab, :any
  prop id, :string, default: nil
  prop page, :string, default: nil

  data nav_items, :list, default: []
  data searching, :boolean, default: false
  data search_term, :string, default: ""

  declare_nav_component("Links to sections of instance settings")

  def render(assigns) do
    assigns
    |> update(:id, fn
      nil -> assigns[:__context__][:current_params]["id"]
      id -> id
    end)
    # only the pages `InstanceSettings` would open for this viewer, so a link never leads to a refusal
    |> assign(Bonfire.UI.Me.SettingsSearchLive.nav_assigns(assigns[:__context__]))
    |> assign(
      :nav_items,
      Bonfire.UI.Me.SettingsViewLive.nav_items(:instance, assigns[:__context__], fn slug ->
        Bonfire.UI.Me.InstanceSettings.access(assigns[:__context__], to_string(slug))
      end)
    )
    # |> debug()
    |> render_sface()
  end
end
