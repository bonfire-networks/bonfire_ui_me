defmodule Bonfire.UI.Me.SettingsNavPagesLive do
  @moduledoc """
  The settings sidebars' nav: the declared categories as the levels of `Bonfire.Common.ConfigSettingsRegistry.nav_categories/2`, folded. A root with no keys of its own is a section, with an icon, that unfolds to its pages; only the section holding the open page starts unfolded, and every one while a term is searched; a section of one page is a link to it (`single_page/1`). A page is a line of text (`Bonfire.UI.Me.SettingsNavPageLinkLive`), a generated page or a link page to a hand-written tab.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  # what `Bonfire.UI.Me.SettingsViewLive.nav_items/3` gives
  prop items, :list, required: true
  prop scope, :atom, default: :user
  prop selected_tab, :any, default: nil
  prop searching, :boolean, default: false

  @doc "Where a nav item links: a link page's `link:`, else its generated page."
  def nav_path(item, scope), do: item[:link] || "/settings/#{scope}/#{item.slug}"

  @doc """
  Whether a nav item is the open tab. A link page's tab is the last segment of its link, as the hand-written tabs are matched by `selected_tab`.

      iex> active?(%{slug: :you_profile, link: "/settings/user/profile"}, "profile")
      true
      iex> active?(%{slug: :appearance}, :appearance)
      true
  """
  def active?(%{link: "" <> link}, selected_tab),
    do: link |> String.split("/") |> List.last() == to_string(selected_tab)

  def active?(item, selected_tab), do: to_string(selected_tab) == to_string(item.slug)

  @doc """
  Whether a section starts unfolded: when one of its pages, or a sub-page of one, is the open tab.

      iex> section_open?(%{pages: [%{slug: :appearance, sub_pages: []}]}, "appearance")
      true
      iex> section_open?(%{pages: [%{slug: :appearance, sub_pages: []}]}, "profile")
      false
  """
  def section_open?(section, selected_tab),
    do:
      Enum.any?(section.pages, fn page ->
        active?(page, selected_tab) or
          Enum.any?(page[:sub_pages] || [], &active?(&1, selected_tab))
      end)

  @doc """
  The page a section links to itself, when it is the only one it holds: not for "Other", whose name says nothing of the page, nor when the page has sub-pages, which show under it.

      iex> single_page(%{kind: :heading, slug: :features, pages: [%{slug: :groups, sub_pages: []}]})
      %{slug: :groups, sub_pages: []}
      iex> single_page(%{kind: :heading, slug: :other, pages: [%{slug: :groups, sub_pages: []}]})
      nil
      iex> single_page(%{kind: :heading, slug: :features, pages: [%{slug: :groups, sub_pages: []}, %{slug: :events, sub_pages: []}]})
      nil
  """
  def single_page(%{kind: :heading, slug: slug, pages: [page]}) when slug != :other,
    do: if((page[:sub_pages] || []) == [], do: page)

  def single_page(_), do: nil

  @doc "A section's icon: its `icon:`, else one for \"Other\" and any section that declares none."
  def section_icon(section), do: section[:icon] || "ph:dots-three-outline"
end
