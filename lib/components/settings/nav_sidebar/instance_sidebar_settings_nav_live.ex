defmodule Bonfire.UI.Me.InstanceSidebarSettingsNavLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop selected_tab, :any
  prop id, :string, default: nil
  prop page, :string, default: nil

  data category_links, :list, default: []

  declare_nav_component("Links to sections of instance settings")

  def render(assigns) do
    assigns
    |> update(:id, fn
      nil -> assigns[:__context__][:current_params]["id"]
      id -> id
    end)
    # only the pages `InstanceSettings` would open for this viewer, so a link never leads to a refusal
    |> assign(
      :category_links,
      Bonfire.UI.Me.SettingsViewLive.categories_at(:instance)
      |> Enum.filter(fn {slug, _name} ->
        Bonfire.UI.Me.InstanceSettings.access(assigns[:__context__], to_string(slug))
      end)
    )
    # |> debug()
    |> render_sface()
  end
end
