defmodule Bonfire.UI.Me.SettingsNavLevelsTest do
  @moduledoc """
  The settings sidebars show the declared categories in three levels: a root with no keys of its own is a heading, its pages are links under it, and a category with a page of its own below a page is a link under that page. A root with keys of its own is a link. While a term is searched, a link narrows the results in place, and only pages holding a result stay, a heading left with none going too.

  The categories are planted in the registry's cached data (and the original put back).
  """
  use Bonfire.UI.Me.ConnCase, async: false
  @moduletag :ui

  alias Bonfire.Common.ConfigSettingsRegistry
  alias Bonfire.UI.Me.SidebarSettingsNavLive

  defmodule Probe do
    use Bonfire.Common.Settings
    use Bonfire.Common.Localise

    Settings.declare_settings_category(:nav_probe_area, name: l("Nav probe area"))

    Settings.declare_settings_category(:nav_probe_page,
      name: l("Nav probe page"),
      parent: :nav_probe_area
    )

    Settings.declare_settings_category(:nav_probe_other,
      name: l("Nav probe other"),
      parent: :nav_probe_area
    )

    Settings.declare_settings_category(:nav_probe_sub,
      name: l("Nav probe sub page"),
      parent: :nav_probe_page,
      page: true
    )

    Settings.declare_settings_category(:nav_probe_keyed, name: l("Nav probe keyed root"))

    def probes do
      Settings.declare_and_get(
        [category: :nav_probe_page, name: l("Page row"), scopes: [:user], type: :integer],
        [:nav_probe, :page],
        nil
      )

      Settings.declare_and_get(
        [category: :nav_probe_other, name: l("Other row"), scopes: [:user], type: :integer],
        [:nav_probe, :other],
        nil
      )

      Settings.declare_and_get(
        [category: :nav_probe_sub, name: l("Sub row"), scopes: [:user], type: :integer],
        [:nav_probe, :sub],
        nil
      )

      Settings.declare_and_get(
        [category: :nav_probe_keyed, name: l("Keyed row"), scopes: [:user], type: :integer],
        [:nav_probe, :keyed],
        nil
      )
    end
  end

  setup do
    original = ConfigSettingsRegistry.cached_data()
    probe = ConfigSettingsRegistry.prepare_data_for_cache([{:bonfire_ui_me, [Probe]}])

    :persistent_term.put(
      ConfigSettingsRegistry,
      Enum.reduce(
        [:settings, :categories, :category_tree],
        Map.put(original, :stamp, probe.stamp),
        fn key, data -> Map.update(data, key, probe[key], &Map.merge(&1, probe[key])) end
      )
    )

    on_exit(fn -> :persistent_term.put(ConfigSettingsRegistry, original) end)
    :ok
  end

  defp nav(context \\ %{}, selected_tab \\ nil) do
    render_component(&SidebarSettingsNavLive.render/1,
      __context__: Map.merge(%{current_params: %{}}, context),
      selected_tab: selected_tab
    )
    |> Floki.parse_document!()
  end

  defp searching(found) do
    %{
      current_url: "/settings/user/search",
      current_params: %{"q" => "probe"},
      settings_search_categories: found
    }
  end

  test "a root without keys is a heading, over its pages, with a sub-link under the page that has one" do
    document = nav()

    # the declared categories have headings too
    summaries = Floki.find(document, "[data-role=settings_pages] > li > details > summary")
    assert [_] = Enum.filter(summaries, &(Floki.text(&1) =~ "Nav probe area"))

    assert [_] =
             Floki.find(
               document,
               "[data-role=settings_pages] details a[href='/settings/user/nav_probe_page']"
             )

    assert [_] =
             Floki.find(
               document,
               "[data-role=settings_pages] details a[href='/settings/user/nav_probe_other']"
             )

    assert [_] =
             Floki.find(
               document,
               "#settings-nav-nav_probe_page [data-role=settings_sub_pages] a[href='/settings/user/nav_probe_sub']"
             )

    assert [] == Floki.find(document, "#settings-nav-nav_probe_page[open]")
  end

  test "a root with keys of its own is a link under the \"Other\" heading, not at the top" do
    document = nav()

    groups = Floki.find(document, "[data-role=settings_pages] > li > details")
    assert other = Enum.find(groups, &(Floki.text(Floki.find(&1, "summary")) =~ "Other"))
    assert "/settings/user/nav_probe_keyed" in Floki.attribute(other, "a", "href")

    assert [] ==
             Floki.find(
               document,
               "[data-role=settings_pages] > li > a[href='/settings/user/nav_probe_keyed']"
             )
  end

  test "the page of the current sub-page is open" do
    assert [_] = Floki.find(nav(%{}, "nav_probe_sub"), "#settings-nav-nav_probe_page[open]")
  end

  test "while searching, links narrow the results, and only pages with a result stay" do
    document = nav(searching([:nav_probe_sub]))

    assert [_] = Floki.find(document, "button[data-in=nav_probe_page][phx-click=narrow]")
    assert [_] = Floki.find(document, "button[data-in=nav_probe_sub][phx-click=narrow]")
    assert [] == Floki.find(document, "[data-role=settings_pages] a[href^='/settings/user/']")
    assert [] == Floki.find(document, "button[data-in=nav_probe_other]")
    assert [] == Floki.find(document, "button[data-in=nav_probe_keyed]")
  end

  test "a heading with no page holding a result is left out while searching" do
    document = nav(searching([:nav_probe_keyed]))

    assert [_] = Floki.find(document, "button[data-in=nav_probe_keyed]")

    headings =
      Floki.find(document, "[data-role=settings_pages] > li > details > summary")
      |> Enum.map(&Floki.text/1)

    assert Enum.any?(headings, &(&1 =~ "Other")), "control: the keyed page's heading stays"
    refute Enum.any?(headings, &(&1 =~ "Nav probe area"))
  end
end
