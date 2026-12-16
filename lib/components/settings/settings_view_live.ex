defmodule Bonfire.UI.Me.SettingsViewLive do
  @moduledoc """
  A settings page generated from declarations: the settings declared in a category (`category:` of `Bonfire.Common.Settings.declare_and_get/4`) that may be stored at the page's scope, each rendered by `Bonfire.UI.Common.DeclaredSettingLive`. Reached through the `{#match _}` fallthrough of the user, account and instance settings dispatchers, at `/settings/<scope>/<category>`.

  Who may open it is the page's to decide: at instance scope `Bonfire.UI.Me.InstanceSettings` refuses the page before it renders. Each row then follows its own key (`in_category/3`): a row the viewer may only read shows its value without a control, and one they may not read is left out.

  Stateful so that its rows are worked out once per category, scope, locale and viewer (`update/2`), not again on every re-render, such as after each save. The locale is part of the key because the rows' labels are translated when worked out (as `Bonfire.UI.Common.NavModule.default_nav/0` keys its cache), and the viewer because rows follow their instance role. A role changed while the page is mounted is still not seen: the per-process `can?` cache would miss it too, so a remount picks up both.
  """
  use Bonfire.UI.Common.Web, :stateful_component

  prop category, :atom, required: true
  prop scope, :any, default: :user

  # set by `update/2`, with `assign` (not `assign_new`), so the data defaults don't stop it
  data computed_for, :any, default: nil
  data rows, :list, default: []
  data sections, :list, default: []

  def update(assigns, socket) do
    socket = assign(socket, assigns)
    category = socket.assigns.category
    scope = socket.assigns[:scope] || :user
    key = {category, scope, Bonfire.Common.Localise.get_locale_id(), current_user_id(socket)}

    if socket.assigns[:computed_for] == key do
      {:ok, socket}
    else
      page = Bonfire.Common.ConfigSettingsRegistry.in_page(category, scope, socket: socket)

      {:ok,
       assign(socket,
         computed_for: key,
         rows: page.rows,
         sections: page.sections
       )}
    end
  end

  @doc "The row a search result links to (`highlight` in the URL's params, kept in the context on every patch), as its `Bonfire.UI.Common.DeclaredSettingLive.dom_id/1`; `nil` when there is none or it isn't text."
  def highlight(context) do
    case e(context, :current_params, "highlight", nil) do
      id when is_binary(id) and id != "" -> id
      _ -> nil
    end
  end

  @doc "Whether a tab slug names a declared settings category that has a page (so the dispatchers render this page for it): not a link page, which links to a hand-written tab, nor one in a parent cycle, whose keys show on their extension's page only."
  def category?(slug) when is_atom(slug) and not is_nil(slug) do
    # untranslated: `InstanceSettings.any_access?/1` asks this for each of them, on every page with a user menu
    Map.has_key?(Bonfire.Common.ConfigSettingsRegistry.declared_categories(), slug) and
      not Bonfire.Common.ConfigSettingsRegistry.link_page?(slug) and
      not Bonfire.Common.ConfigSettingsRegistry.category_in_cycle?(
        slug,
        Bonfire.Common.ConfigSettingsRegistry.category_tree()
      )
  end

  def category?(_), do: false

  @doc """
  What the settings sidebars show of the declared categories at a `scope`: `Bonfire.Common.ConfigSettingsRegistry.nav_categories/2`, kept to the pages `access` (a function of the slug) lets the viewer open, the link pages whose `if:` holds for them and, while a term is searched, to those holding a result (`Bonfire.UI.Me.SettingsSearchLive.filter_nav/2`, which also decides whether one is on), a heading left with no page dropped.
  """
  def nav_items(scope, context, access \\ fn _slug -> true end) do
    tree = Bonfire.Common.ConfigSettingsRegistry.category_tree()

    found =
      tree
      |> Map.keys()
      |> Enum.map(&{&1, nil})
      |> Bonfire.UI.Me.SettingsSearchLive.filter_nav(context)
      |> Enum.map(fn {slug, _} -> slug end)

    # a page holds a result when the category of the result is the page or sits below it
    shown? = fn slug ->
      !!access.(slug) and Enum.any?(found, &(slug in (tree[&1][:path] || [&1])))
    end

    show_page = fn page ->
      if shown?.(page.slug) and link_shown?(page, context),
        do: %{page | sub_pages: Enum.filter(page.sub_pages, &shown?.(&1.slug))}
    end

    Bonfire.Common.ConfigSettingsRegistry.nav_categories(scope)
    |> Enum.flat_map(fn
      %{kind: :heading, pages: pages} = heading ->
        case Enum.flat_map(pages, &List.wrap(show_page.(&1))) do
          [] -> []
          pages -> [%{heading | pages: pages}]
        end

      page ->
        List.wrap(show_page.(page))
    end)
  end

  # a link page shows only while the module declaring it is enabled, as the hand-written links checked their extension, and when its `if:` holds
  defp link_shown?(%{link: "" <> _} = page, context),
    do:
      Bonfire.Common.Extend.module_enabled?(page[:declared_in], context) and
        Bonfire.Common.ConfigSettingsRegistry.shown_to?(page[:if], context)

  defp link_shown?(_page, _context), do: true

  @doc "The name, translated, of the link page whose `link:` is the path of `url`, so a hand-written tab is titled as the sidebar names it; `nil` when none links there."
  def link_title(url) when is_binary(url) do
    path = URI.parse(url).path

    # untranslated, then the one found
    Enum.find_value(Bonfire.Common.ConfigSettingsRegistry.declared_categories(), fn {slug,
                                                                                     declaration} ->
      if declaration[:link] == path,
        do: Bonfire.Common.ConfigSettingsRegistry.category(slug)[:name]
    end)
  end

  def link_title(_), do: nil

  @doc "A declared category's name, translated, for a tab slug, to title its page; `nil` when the slug names no declared category."
  def get_title(slug) do
    slug = maybe_to_atom!(slug)
    if category?(slug), do: Bonfire.Common.ConfigSettingsRegistry.category(slug)[:name]
  end
end
