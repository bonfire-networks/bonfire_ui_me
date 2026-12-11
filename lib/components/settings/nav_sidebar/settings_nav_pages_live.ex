defmodule Bonfire.UI.Me.SettingsNavPagesLive do
  @moduledoc """
  The generated part of the settings sidebars: the declared categories as the nav levels of `Bonfire.Common.ConfigSettingsRegistry.nav_categories/2`. A root with no keys of its own is a heading, over its pages (this component renders itself for them); a page is a link; a category with a page of its own below a page is a link under it, folded away with `Bonfire.UI.Common.SidebarChildLinks`.

  While a term is searched a link narrows the results in place (the results component handles `narrow`), so no URL changes and the nav stays as it is.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  # what `Bonfire.UI.Me.SettingsViewLive.nav_items/3` gives
  prop items, :list, required: true
  prop scope, :atom, default: :user
  prop selected_tab, :any, default: nil
  prop searching, :boolean, default: false
  # the `data-role` of the list
  prop role, :string, default: "settings_pages"

  defp sub_pages(page, selected_tab) do
    Enum.map(
      page.sub_pages,
      &Map.put(&1, :active?, to_string(selected_tab) == to_string(&1.slug))
    )
  end
end
