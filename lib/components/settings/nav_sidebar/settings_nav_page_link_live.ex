defmodule Bonfire.UI.Me.SettingsNavPageLinkLive do
  @moduledoc """
  One page of the settings nav (`Bonfire.UI.Me.SettingsNavPagesLive`), as text: a link to the page (a generated page, or a link page's hand-written tab), its sub-pages under it while it or one of them is open. While a term is searched it narrows the results in place instead (the results component handles `narrow`), so no URL changes.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  # a page of `Bonfire.UI.Me.SettingsViewLive.nav_items/3`
  prop page, :map, required: true
  prop scope, :atom, default: :user
  prop selected_tab, :any, default: nil
  prop searching, :boolean, default: false

  @doc "The classes of a page row: muted, in full colour on a soft fill when it is the open page."
  def row_class(active?),
    do: [
      "block w-full rounded-field px-2.5 py-1.5 text-left type-meta transition-colors duration-150 motion-reduce:transition-none",
      if(active?,
        do: "bg-fill text-base-content",
        else: "text-muted hover:text-base-content"
      )
    ]

  @doc "A page's sub-pages, each with `active?`."
  def sub_pages(page, selected_tab),
    do:
      Enum.map(
        page[:sub_pages] || [],
        &Map.put(&1, :active?, Bonfire.UI.Me.SettingsNavPagesLive.active?(&1, selected_tab))
      )
end
