defmodule Bonfire.UI.Me.DashboardSettingsTest do
  @moduledoc "Dashboard settings: its widgets as a list per area, and what's changed there is what the dashboard renders."
  use Bonfire.UI.Me.ConnCase, async: false

  @settings "/settings/user/dashboard"
  @main_area "[data-role=widget_area][data-area=main]"
  @sidebar_area "[data-role=widget_area][data-area=sidebar]"

  setup do
    # the widgets a flavour shows on every page sit in the same sidebar, under the dashboard's own
    Process.put([:bonfire_ui_common, Bonfire.UI.Common.LayoutLive, :widgets], [])

    account = fake_account!()
    me = fake_user!(account)

    {:ok, conn: conn(user: me, account: account), me: me}
  end

  # every widget the dashboard's main area offers, in order, as `%{key, name, widget}`
  defp options(me),
    do:
      Enum.map(
        Bonfire.UI.Common.Widgets.offered({Bonfire.Web.Views.DashboardLive, :main}, me),
        &%{key: &1.id, name: &1.name, widget: &1, included: &1.included}
      )

  # the ones the dashboard shows
  defp shown(me), do: Enum.filter(options(me), & &1.included)

  # a custom feed preset of the user's, hidden from the feed tabs; returns its name and the user the put returns, as settings are preloaded on it and a later put on the old user would drop the preset
  defp put_hidden_preset(me, slug) do
    name = Faker.Lorem.sentence()

    assert {:ok, %{__context__: %{current_user: me}}} =
             Bonfire.Common.Settings.put(
               [:bonfire_social, Bonfire.Social.Feeds, :feed_presets, slug],
               %{
                 name: name,
                 icon: "ph:rss-simple-fill",
                 exclude_from_nav: true,
                 filters: %{feed_name: :local}
               },
               current_user: me
             )

    {name, me}
  end

  # positions of the main-area widgets as the dashboard renders them
  defp dashboard_order(conn) do
    {:ok, _view, html} = live(conn, "/dashboard")

    html
    |> Floki.parse_document!()
    |> Floki.find("#dashboard_main_widgets [data-item]")
    |> Enum.flat_map(&Floki.attribute(&1, "data-item"))
  end

  # the ids of the rows in an area of the settings page, in order
  defp row_ids(view, area_selector) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find("#{area_selector} [data-widget-id]")
    |> Enum.flat_map(&Floki.attribute(&1, "data-widget-id"))
  end

  # an area's draggable list on the settings page: its `data-parent` and the `data-item` of each row, as the Draggable hook reads them
  defp list(view, area_selector) do
    [list] =
      view
      |> render()
      |> Floki.parse_document!()
      |> Floki.find("#{area_selector} ul[phx-hook=Draggable]")

    [parent] = Floki.attribute(list, "data-parent")
    [event] = Floki.attribute(list, "data-event")

    items =
      list
      |> Floki.find("[data-widget-id]")
      |> Map.new(fn li ->
        {hd(Floki.attribute(li, "data-widget-id")), hd(Floki.attribute(li, "data-item"))}
      end)

    %{parent: parent, event: event, items: items}
  end

  # what the Draggable hook sends on a drop (LiveViewTest runs no JS)
  defp drop(view, area_selector, source_id, to_area_selector, target_ids) do
    from = list(view, area_selector)
    to = if to_area_selector == area_selector, do: from, else: list(view, to_area_selector)
    items = Map.merge(to.items, from.items)

    view
    |> element("#{area_selector} ul[phx-hook=Draggable]")
    |> render_hook(from.event, %{
      "old_index" => 0,
      "new_index" => Enum.find_index(target_ids, &(&1 == source_id)),
      "parent_item" => from.parent,
      "source_item" => items[source_id],
      "target_parent" => to.parent,
      "target_order" => Enum.map(target_ids, &items[&1])
    })
  end

  # a widget's "…" sheet, whose content renders once it's open
  defp open_options(view, id),
    do:
      view
      |> element("li[data-role=widget_row][data-widget-id=#{id}] [data-role=open_modal]")
      |> render_click()

  defp remove(view, id) do
    open_options(view, id)

    view
    |> element("[data-role=widget_options][data-widget-id=#{id}] [data-role=remove_widget]")
    |> render_click()
  end

  # the sheet's widgets render once it's open
  defp open_add(view, area),
    do:
      view
      |> element("#{area_selector(area)} #add_widget_row_#{area} [data-role=open_modal]")
      |> render_click()

  defp area_selector(area), do: "[data-role=widget_area][data-area=#{area}]"

  defp add(view, id, area),
    do: view |> element("#add_widget_row_#{area}_#{id}") |> render_click()

  # needs the Add sheet or a widget's options open
  defp write_custom(view, title, text),
    do:
      view
      |> form("form[data-role=custom_widget_form]", %{"title" => title, "text" => text})
      |> render_submit()

  test "settings has a Dashboard page, above Feeds", %{conn: conn} do
    {:ok, _view, html} = live(conn, @settings)

    nav =
      Floki.parse_document!(html)
      |> Floki.find("a[href]")
      |> Enum.flat_map(&Floki.attribute(&1, "href"))

    dashboard_at = Enum.find_index(nav, &(&1 == @settings))
    feeds_at = Enum.find_index(nav, &(&1 == "/settings/user/feeds"))

    assert dashboard_at, "the settings nav links to the dashboard page"
    assert dashboard_at < feeds_at
  end

  # case 1
  test "lists both areas, each widget with its options and a handle, with no Customize", %{
    conn: conn,
    me: me
  } do
    Process.put([:bonfire, Bonfire.Web.Views.DashboardLive, :widgets],
      main: [:suggested_profiles, :instance_pinned],
      sidebar: [:community_rules, :mods]
    )

    {:ok, view, _html} = live(conn, @settings)

    assert row_ids(view, @main_area) == Enum.map(shown(me), &to_string(&1.key))
    assert row_ids(view, @sidebar_area) == ["community_rules", "mods"]

    # each row is the widget's name and controls, never its content
    assert has_element?(view, "#{@sidebar_area} [data-widget-id=mods]", "Moderators")
    assert has_element?(view, "#{@sidebar_area} [data-widget-id=mods] [data-role=move_widget]")

    refute has_element?(view, "[data-role=widget_areas] aside")

    refute has_element?(view, "[data-role=customize_widgets]")
    refute has_element?(view, "[data-role=widgets_edit_bar]")

    # custom widgets are the instance's to write
    open_add(view, "main")
    refute has_element?(view, "[data-role=custom_widget]")
  end

  test "a row says what its widget is set to, and its options change that, for that member only",
       %{conn: conn} do
    Process.put([:bonfire, Bonfire.Web.Views.DashboardLive, :widgets],
      main: [:instance_pinned, :suggested_profiles],
      sidebar: []
    )

    label = "[data-widget-id=instance_pinned] [data-role=widget_setting_label]"

    {:ok, view, _html} = live(conn, @settings)
    assert has_element?(view, label, "Carousel")
    refute has_element?(view, "[data-widget-id=suggested_profiles] [data-role=widget_setting_label]")

    open_options(view, "instance_pinned")

    view
    |> element("[data-role=widget_options] form[data-role=widget_setting]")
    |> render_change(%{
      "_target" => ["Elixir.Bonfire.UI.Reactions.PinnedCarouselLive", "layout"],
      "Elixir.Bonfire.UI.Reactions.PinnedCarouselLive" => %{"layout" => "stacked"},
      "_quiet" => "true"
    })

    assert has_element?(view, label, "One under the other")
    # in the sheet too, which is still open
    assert has_element?(view, "[data-role=widget_options] option[value=stacked][selected]")
    refute has_element?(view, "[data-role=widget_options] option[value=carousel][selected]")

    other_account = fake_account!()

    {:ok, other, _html} =
      live(conn(user: fake_user!(other_account), account: other_account), @settings)

    assert has_element?(other, label, "Carousel")
  end

  # case 2
  test "removing a row takes the widget off that member's dashboard, and Undo puts it back", %{
    conn: conn,
    me: me
  } do
    %{key: key, widget: widget} = List.last(shown(me))
    module = to_string(widget.module)
    assert module in dashboard_order(conn)

    {:ok, view, _html} = live(conn, @settings)
    remove(view, key)

    refute has_element?(view, "#{@main_area} [data-widget-id=#{key}]")
    refute module in dashboard_order(conn)

    view |> element("[data-role=undo_remove_widget]") |> render_click()

    assert has_element?(view, "#{@main_area} [data-widget-id=#{key}]")
    assert module in dashboard_order(conn)
  end

  test "Use instance defaults puts back a row the member removed; the instance's page has none",
       %{conn: conn, me: me} do
    %{key: key, widget: widget} = List.last(shown(me))
    module = to_string(widget.module)

    {:ok, view, _html} = live(conn, @settings)
    remove(view, key)
    refute module in dashboard_order(conn)

    view |> element("[data-role=customize_reset_layout]") |> render_click()

    assert has_element?(view, "#{@main_area} [data-widget-id=#{key}]")
    assert module in dashboard_order(conn)

    # the instance's page holds the defaults themselves
    account = fake_account!()

    {:ok, view, _html} =
      live(conn(user: fake_admin!(account), account: account), "/settings/instance/dashboard")

    assert has_element?(view, "[data-role=widget_areas]")
    refute has_element?(view, "[data-role=customize_reset_layout]")
  end

  describe "the sidebar" do
    @sidebar_keys [:bonfire, Bonfire.Web.Views.DashboardLive, :widgets]

    # the ids of the widgets in an area of the dashboard, in the order it renders them
    defp area_widget_ids(conn, area_selector) do
      {:ok, _view, html} = live(conn, "/dashboard")

      html
      |> Floki.parse_document!()
      |> Floki.find("#{area_selector} [data-widget-id]")
      |> Enum.flat_map(&Floki.attribute(&1, "data-widget-id"))
    end

    test "shows the flavour's sidebar widgets, in its order", %{conn: conn} do
      Process.put(@sidebar_keys, sidebar: [:community_rules, :mods])

      assert ["community_rules", "mods"] ==
               area_widget_ids(conn, "[data-id=secondary_sidebar_widgets]")
    end

    test "a member removes a sidebar widget, and only their sidebar loses it", %{conn: conn} do
      Process.put(@sidebar_keys, sidebar: [:community_rules, :mods])

      other_account = fake_account!()
      other_conn = conn(user: fake_user!(other_account), account: other_account)

      assert "mods" in area_widget_ids(conn, "[data-id=secondary_sidebar_widgets]")

      {:ok, view, _html} = live(conn, @settings)
      remove(view, "mods")

      sidebar = area_widget_ids(conn, "[data-id=secondary_sidebar_widgets]")
      refute "mods" in sidebar
      assert "community_rules" in sidebar

      assert "mods" in area_widget_ids(other_conn, "[data-id=secondary_sidebar_widgets]")
    end

    test "a member drags a sidebar widget to the main area", %{conn: conn} do
      Process.put(@sidebar_keys,
        main: [:suggested_profiles, :instance_pinned],
        sidebar: [:community_rules, :mods, :trending_links]
      )

      {:ok, view, _html} = live(conn, @settings)

      # the layout's right sidebar is hidden, and the two areas sit side by side
      refute has_element?(view, "[data-id=secondary_sidebar_widgets]")
      assert "community_rules" in row_ids(view, @sidebar_area)

      drop(view, @sidebar_area, "community_rules", @main_area, [
        "suggested_profiles",
        "community_rules",
        "instance_pinned"
      ])

      assert row_ids(view, @main_area) == [
               "suggested_profiles",
               "community_rules",
               "instance_pinned"
             ]

      refute "community_rules" in row_ids(view, @sidebar_area)

      assert "community_rules" in area_widget_ids(conn, "#dashboard_main_widgets")
      refute "community_rules" in area_widget_ids(conn, "[data-id=secondary_sidebar_widgets]")
    end

    test "dragging a sidebar widget on the dashboard saves the order settings shows", %{
      conn: conn
    } do
      Process.put(@sidebar_keys, sidebar: [:community_rules, :mods])

      {:ok, view, html} = live(conn, "/dashboard")

      [list] =
        html
        |> Floki.parse_document!()
        |> Floki.find("[data-id=secondary_sidebar_widgets] ul[phx-hook=Draggable]")

      [parent] = Floki.attribute(list, "data-parent")
      [event] = Floki.attribute(list, "data-event")

      [rules, mods] =
        list |> Floki.find("[data-widget-id]") |> Enum.flat_map(&Floki.attribute(&1, "data-item"))

      view
      |> element("[data-id=secondary_sidebar_widgets] ul[phx-hook=Draggable]")
      |> render_hook(event, %{
        "old_index" => 1,
        "new_index" => 0,
        "parent_item" => parent,
        "source_item" => mods,
        "target_parent" => parent,
        "target_order" => [mods, rules]
      })

      assert ["mods", "community_rules"] ==
               area_widget_ids(conn, "[data-id=secondary_sidebar_widgets]")

      {:ok, settings, _html} = live(conn, @settings)
      assert ["mods", "community_rules"] == row_ids(settings, @sidebar_area)
    end
  end

  # LiveViewTest runs no JS, so these check the markup the Draggable hook reads, and the event it sends
  describe "dragging rows in settings" do
    @drag_keys [:bonfire, Bonfire.Web.Views.DashboardLive, :widgets]

    setup do
      Process.put(@drag_keys,
        main: [:suggested_profiles, :instance_pinned],
        sidebar: [:community_rules, :mods, :trending_links]
      )

      :ok
    end

    test "the two areas can be dragged, within and between them", %{conn: conn} do
      {:ok, view, _html} = live(conn, @settings)
      doc = view |> render() |> Floki.parse_document!()

      [main] = Floki.find(doc, "#{@main_area} ul[phx-hook=Draggable]")
      [sidebar] = Floki.find(doc, "#{@sidebar_area} ul[phx-hook=Draggable]")

      for list <- [main, sidebar] do
        assert Floki.attribute(list, "data-event") == ["Bonfire.UI.Common.Widgets:reorder"]
        assert [_ | _] = Floki.attribute(list, "data-sortable-group")
      end

      assert Floki.attribute(main, "data-sortable-group") ==
               Floki.attribute(sidebar, "data-sortable-group")

      assert Floki.attribute(main, "data-parent") == ["dashboard_main_widgets"]
      assert Floki.attribute(sidebar, "data-parent") == ["dashboard_sidebar_widgets"]

      for list <- [main, sidebar], row <- Floki.find(list, "[data-widget-id]") do
        assert [_] = Floki.attribute(row, "data-item")
        assert [_ | _] = Floki.find(row, "[data-role=move_widget][data-sortable-handler]")
      end
    end

    test "dragging a row within an area saves the order", %{conn: conn} do
      {:ok, view, _html} = live(conn, @settings)

      assert ["suggested_profiles", "instance_pinned"] = row_ids(view, @main_area)

      drop(view, @main_area, "instance_pinned", @main_area, [
        "instance_pinned",
        "suggested_profiles"
      ])

      assert row_ids(view, @main_area) == ["instance_pinned", "suggested_profiles"]

      assert dashboard_order(conn) == [
               "Elixir.Bonfire.UI.Reactions.PinnedCarouselLive",
               "Elixir.Bonfire.UI.Social.WidgetSuggestedProfilesLive"
             ]
    end

    test "dragging a row to the sidebar moves it there, in the dropped position", %{conn: conn} do
      {:ok, view, _html} = live(conn, @settings)

      drop(view, @main_area, "suggested_profiles", @sidebar_area, [
        "community_rules",
        "suggested_profiles",
        "mods",
        "trending_links"
      ])

      refute "suggested_profiles" in row_ids(view, @main_area)

      assert row_ids(view, @sidebar_area) ==
               ["community_rules", "suggested_profiles", "mods", "trending_links"]

      sidebar_on_page = area_widget_ids(conn, "[data-id=secondary_sidebar_widgets]")
      assert Enum.find_index(sidebar_on_page, &(&1 == "suggested_profiles")) == 1
      refute "suggested_profiles" in area_widget_ids(conn, "#dashboard_main_widgets")
    end

    test "a drop the widget's width doesn't allow changes nothing", %{conn: conn} do
      {:ok, view, _html} = live(conn, @settings)

      main = row_ids(view, @main_area)
      sidebar = row_ids(view, @sidebar_area)

      # the Spotlight is only for the main area
      drop(view, @main_area, "instance_pinned", @sidebar_area, ["instance_pinned" | sidebar])

      assert_reply(view, %{refused: true})
      assert row_ids(view, @main_area) == main
      assert row_ids(view, @sidebar_area) == sidebar
      assert "Elixir.Bonfire.UI.Reactions.PinnedCarouselLive" in dashboard_order(conn)
    end
  end

  describe "the latest-activity feed" do
    defp dashboard_html(conn) do
      {:ok, _view, html} = live(conn, "/dashboard")
      html
    end

    defp has_feed?(html),
      do: Floki.find(Floki.parse_document!(html), "[data-id=feed]") != []

    defp position(html, selector) do
      # where an element starts in the page, to compare which comes first
      [{_, attrs, _} | _] = Floki.find(Floki.parse_document!(html), selector)
      {"id", id} = List.keyfind(attrs, "id", 0) || {"id", nil}
      :binary.match(html, ~s(id="#{id}")) |> elem(0)
    end

    test "is off unless chosen", %{conn: conn} do
      refute has_feed?(dashboard_html(conn))
    end

    test "is a widget like the others: offered in the main area's Add sheet, and added last", %{
      conn: conn
    } do
      {:ok, view, _html} = live(conn, @settings)

      refute "feed" in row_ids(view, @main_area)
      open_add(view, "main")
      assert has_element?(view, "[data-role=add_widget][data-widget-id=feed]", "Feed")

      add(view, "feed", "main")

      assert List.last(row_ids(view, @main_area)) == "feed"

      html = dashboard_html(conn)
      assert has_feed?(html)
      assert position(html, "#dashboard_main_widgets") < position(html, "#feed-tabs")
      assert List.last(dashboard_order(conn)) == "Elixir.Bonfire.UI.Social.WidgetFeedLive"
    end

    test "with every widget hidden, the dashboard is just the feed", %{conn: conn, me: me} do
      for %{key: key} <- options(me) do
        Bonfire.Common.Settings.put([Bonfire.Web.Views.DashboardLive, :include, key], false,
          current_user: me
        )
      end

      Bonfire.Common.Settings.put([Bonfire.Web.Views.DashboardLive, :include, :feed], true,
        current_user: me
      )

      html = dashboard_html(conn)

      assert has_feed?(html)
      refute html =~ "You can customise your dashboard"
    end

    # case 6, the select that was its own form under the lists
    test "the Feed's options offer every feed I may choose, and choosing one changes the dashboard's feed, not the default feed",
         %{conn: conn, me: me} do
      # a feed that no fallback would pick: it sorts after the built-in ones
      {name, me} = put_hidden_preset(me, :dashboard_custom)

      {:ok, _} =
        Bonfire.Common.Settings.put([Bonfire.Web.Views.DashboardLive, :include, :feed], true,
          current_user: me
        )

      feed_select = "[data-role=widget_options][data-widget-id=feed] select"

      conn
      |> visit(@settings)
      |> click_button("[data-role=widget_row][data-widget-id=feed] [data-role=open_modal]", "")
      |> assert_has("#{feed_select} option[value=local]", text: "Local")
      |> assert_has("#{feed_select} option[value=dashboard_custom]", text: name)
      # by its selector, not within the sheet: `within` hides the form the select belongs to
      |> PhoenixTest.select(feed_select, "Feed shown on the dashboard", option: name)
      |> visit("/settings/user/feeds")
      |> assert_has("#default-feed-select option[value=my][selected]")
      |> visit("/dashboard")
      |> assert_has("[data-id=feed] #feed-tab-dashboard_custom[aria-current=page]")
    end

    test "whoever chose the old feed-only mode keeps a feed", %{conn: conn, me: me} do
      Bonfire.Common.Settings.put([Bonfire.Web.Views.DashboardLive, :default_feed], :my,
        current_user: me
      )

      assert has_feed?(dashboard_html(conn))
    end
  end

  describe "the chosen feed and its tabs" do
    # feed on, Polls as the widget's feed; keep the user each put returns, as settings are preloaded on it
    setup %{me: me} do
      {:ok, %{__context__: %{current_user: me}}} =
        Bonfire.Common.Settings.put([Bonfire.UI.Social.WidgetFeedLive, :feed], :polls,
          current_user: me
        )

      {:ok, %{__context__: %{current_user: me}}} =
        Bonfire.Common.Settings.put([Bonfire.Web.Views.DashboardLive, :include, :feed], true,
          current_user: me
        )

      socket = %Phoenix.LiveView.Socket{
        assigns: %{__context__: %{current_user: me}, __changed__: %{}}
      }

      {:ok, me: me, socket: socket}
    end

    test "is the feed chosen for the widget", %{socket: socket} do
      feed = Bonfire.UI.Social.WidgetFeedLive.feed_props(socket)

      assert feed[:feed_name] == :polls
    end

    test "with no choice and :my as the default feed, it shows another feed" do
      # someone who never chose a widget feed, unlike the setup's user
      {:ok, %{__context__: %{current_user: other}}} =
        Bonfire.Common.Settings.put(
          [Bonfire.UI.Social.FeedLive, :default_feed],
          :my,
          current_user: fake_user!(fake_account!())
        )

      socket = %Phoenix.LiveView.Socket{
        assigns: %{__context__: %{current_user: other}, __changed__: %{}}
      }

      feed = Bonfire.UI.Social.WidgetFeedLive.feed_props(socket)

      assert feed[:feed_name]
      refute feed[:feed_name] == :my
    end

    test "with no choice, reordering the feed tabs or pinning a feed doesn't change the feed shown" do
      # a flavour may choose the feed in its config (eg. community's My groups), and a feed that doesn't exist counts as no choice
      Process.put([:bonfire_ui_social, Bonfire.UI.Social.WidgetFeedLive, :feed], :no_such_feed)

      {:ok, %{__context__: %{current_user: other}}} =
        Bonfire.Common.Settings.put([Bonfire.Web.Views.DashboardLive, :include, :feed], true,
          current_user: fake_user!(fake_account!())
        )

      presets = Bonfire.UI.Social.FeedNavigation.list_presets(current_user: other)
      shown = Bonfire.UI.Social.FeedNavigation.widget_feed(presets, current_user: other)
      ids = Enum.map(presets, fn {id, _} -> to_string(id) end)

      conn(user: other)
      |> visit("/dashboard")
      |> wait_async()
      |> assert_has("[data-id=feed] #feed-tab-#{shown}[aria-current=page]")
      |> PhoenixTest.unwrap(fn view ->
        render_hook(view, "Bonfire.Social.Feeds:preset_nav_reorder", %{
          "target_order" => Enum.reverse(ids)
        })
      end)
      |> assert_has("[data-id=feed] #feed-tab-#{shown}[aria-current=page]")
      # saving a preset moves it to the end of the user's presets
      |> click_button("#feed-tabs-manage button", "")
      # whether the feed starts pinned depends on the flavour (eg. My groups, where groups are enabled, doesn't)
      |> then(fn session ->
        if presets[shown][:exclude_from_nav] == false,
          do: session,
          else:
            session
            |> click_button("#pin-feed-preset-#{shown}", "Pin to feed tabs")
            |> assert_has("[data-id=feed] #feed-tab-#{shown}[aria-current=page]")
      end)
      |> click_button("#pin-feed-preset-#{shown}", "Unpin from feed tabs")
      |> assert_has("#feed-presets-more #feed-preset-#{shown}")
      |> assert_has("[data-id=feed] #feed-tab-#{shown}[aria-current=page]")
    end

    test "?feed=local shows the Local feed, headed by its title, with its tab active",
         %{conn: conn, socket: socket} do
      feed = Bonfire.UI.Social.WidgetFeedLive.feed_props(socket, "local")
      assert feed[:feed_name] == :local

      conn
      |> visit("/dashboard?feed=local")
      |> assert_has("#feed_heading", text: feed[:page_title])
      |> assert_has("[data-id=feed] #feed-tab-local[aria-current=page]")
    end

    test "an unknown ?feed falls back to the widget's feed", %{socket: socket} do
      feed = Bonfire.UI.Social.WidgetFeedLive.feed_props(socket, "nonsense")

      assert feed[:feed_name] == :polls
    end

    # on the dashboard, the tab that stays is the widget's feed's, not the default feed's (that one stays on `/feed`)
    test "the widget's feed's tab shows while another tab is open, even when it is hidden from the tabs",
         %{conn: conn, me: me} do
      {_name, me} = put_hidden_preset(me, :dashboard_default)

      assert {:ok, _} =
               Bonfire.Common.Settings.put(
                 [Bonfire.UI.Social.WidgetFeedLive, :feed],
                 :dashboard_default,
                 current_user: me
               )

      conn
      |> visit("/dashboard?feed=local")
      |> assert_has("[data-id=feed] #feed-tab-local[aria-current=page]")
      |> assert_has(
        "[data-id=feed] a#feed-tab-dashboard_default[href='/dashboard?feed=dashboard_default']"
      )
    end

    test "other hidden presets stay out of the tabs", %{conn: conn, me: me} do
      {_name, _me} = put_hidden_preset(me, :dashboard_hidden)

      conn
      |> visit("/dashboard")
      |> assert_has("[data-id=feed] #feed-tabs")
      |> refute_has("#feed-tab-dashboard_hidden")
    end

    test "tabs link to the dashboard, not to the feed pages", %{conn: conn} do
      conn
      |> visit("/dashboard")
      |> assert_has("[data-id=feed] a#feed-tab-local[href='/dashboard?feed=local']")
      |> refute_has("[data-id=feed] a[href^='/feed/']")
    end
  end

  describe "saved order" do
    test "a widget missing from the saved order goes after the placed ones, rather than tying with one",
         %{conn: conn, me: me} do
      [first, second, third | _] = options(me)

      # an order saved before `first` was offered, or while it was hidden
      {:ok, _} =
        Bonfire.Common.Settings.LiveHandler.save_widget_order(
          :dashboard_main_widgets,
          [third.widget.module, second.widget.module],
          current_user: me
        )

      assert [third_module, second_module | rest] = dashboard_order(conn)
      assert third_module == to_string(third.widget.module)
      assert second_module == to_string(second.widget.module)
      assert to_string(first.widget.module) in rest
    end

    test "settings lists them in the same order as the dashboard", %{conn: conn, me: me} do
      [first, second | _] = options(me)

      {:ok, _} =
        Bonfire.Common.Settings.LiveHandler.save_widget_order(
          :dashboard_main_widgets,
          Enum.map(
            [second, first | options(me) |> Enum.drop(2)],
            &Bonfire.UI.Common.WidgetsLive.order_key(&1.widget)
          ),
          current_user: me
        )

      {:ok, view, _html} = live(conn, @settings)

      settings_modules =
        view
        |> row_ids(@main_area)
        |> Enum.map(fn key ->
          Enum.find(options(me), &(to_string(&1.key) == key)).widget
          |> Map.fetch!(:module)
          |> to_string()
        end)

      assert settings_modules == dashboard_order(conn)
    end
  end

  describe "spotlight" do
    setup do
      Bonfire.Social.Pins.list_spotlight_activities(cache: :reset)
      on_exit(fn -> Bonfire.Social.Pins.list_spotlight_activities(cache: :reset) end)
      :ok
    end

    test "is hidden when nothing is pinned", %{conn: conn} do
      conn
      |> visit("/dashboard")
      |> wait_async()
      |> refute_has("[data-role=widget-empty-state]", text: "Nothing in the spotlight yet")
      |> refute_has("#instance_pinned_widget aside")
    end

    test "shows a pinned post", %{conn: conn} do
      admin = fake_admin!(fake_account!())

      {:ok, post} =
        Bonfire.Posts.publish(
          current_user: admin,
          post_attrs: %{post_content: %{html_body: "a public post in the dashboard spotlight"}},
          boundary: "public"
        )

      Bonfire.Social.Pins.pin(admin, post, :instance)
      Bonfire.Social.Pins.list_spotlight_activities(cache: :reset)

      conn
      |> visit("/dashboard")
      |> wait_async()
      |> assert_has("[data-role=pinned_card]", text: "a public post in the dashboard spotlight")
    end
  end

  describe "widgets from the registry" do
    # Config.get reads these per test process
    @widgets_keys [:bonfire, Bonfire.Web.Views.DashboardLive, :widgets]
    @welcome_keys [:bonfire, :ui, :theme, :instance_welcome, :description]

    test "the dashboard shows the flavour's widgets, in the flavour's order", %{conn: conn} do
      Process.put(@widgets_keys, main: [:suggested_profiles, :instance_pinned])

      assert dashboard_order(conn) == [
               "Elixir.Bonfire.UI.Social.WidgetSuggestedProfilesLive",
               "Elixir.Bonfire.UI.Reactions.PinnedCarouselLive"
             ]
    end

    test "the instance's welcome text shows first when the flavour lists it", %{conn: conn} do
      Process.put(@widgets_keys, main: [:welcome, :suggested_profiles])
      Process.put(@welcome_keys, "Welcome to the **hall**")

      assert ["Elixir.Bonfire.UI.Common.WidgetWelcomeLive" | _] = dashboard_order(conn)

      conn
      |> visit("/dashboard")
      |> wait_async()
      |> assert_has("[data-id=widget_welcome] strong", text: "hall")
    end

    # facts show under the welcome text by default, and alone when there is no text
    test "with no welcome text, the welcome block shows only the instance's facts", %{conn: conn} do
      Process.put(@widgets_keys, main: [:welcome, :suggested_profiles])

      # an admin who empties the field saves "" (`nil` would fall back to the flavour's default text)
      Process.put(@welcome_keys, "")

      conn
      |> visit("/dashboard")
      |> wait_async()
      |> assert_has("[data-id=widget_welcome] [data-id=welcome_facts] #welcome-facts")
      |> refute_has("[data-id=widget_welcome] .prose")
    end
  end

  describe "instance defaults" do
    @instance_settings "/settings/instance/dashboard"
    @order_keys [:ui, :widget_order, :dashboard_main_widgets]

    # instance-scope settings are mirrored into the global Application env, which the sandbox doesn't roll back, so they're cleared before and after each test
    defp clear_instance_dashboard_settings(keys_list) do
      # `Config.delete/2` raises when a parent key has no value yet, so only clear what's there
      for keys <- keys_list,
          Bonfire.Common.Config.get(keys, nil) != nil do
        [otp_app | keys] = Bonfire.Common.Config.keys_tree(keys)
        Bonfire.Common.Config.delete(keys, otp_app)
      end
    end

    setup %{me: me} do
      account = fake_account!()
      admin = fake_admin!(account)

      clear = fn ->
        clear_instance_dashboard_settings([
          [Bonfire.Web.Views.DashboardLive, :include],
          [Bonfire.Web.Views.DashboardLive, :area],
          [Bonfire.Web.Views.HomeLive, :include],
          [Bonfire.Web.Views.AboutLive, :include],
          [Bonfire.Web.Views.AboutLive, :area],
          [Bonfire.UI.Common.Widgets, :custom],
          @order_keys,
          [:ui, :widget_order, :dashboard_sidebar_widgets],
          [:ui, :widget_order, :home_main_widgets],
          [:ui, :widget_order, :about_main_widgets],
          [:ui, :widget_order, :about_sidebar_widgets]
        ])
      end

      clear.()
      on_exit(clear)

      {:ok, admin: admin, admin_conn: conn(user: admin, account: account), user: me}
    end

    test "the instance page is the user page, as rows, with the feed in the Add sheet", %{
      admin_conn: admin_conn,
      user: user
    } do
      {:ok, view, _html} = live(admin_conn, @instance_settings)

      assert row_ids(view, @main_area) == Enum.map(shown(user), &to_string(&1.key))
      open_add(view, "main")
      assert has_element?(view, "[data-role=add_widget][data-widget-id=feed]")

      # the Dashboard tab hides the layout's right sidebar, as its own area sits beside the main one
      refute has_element?(view, "[data-id=secondary_sidebar_widgets]")
    end

    test "removing a row there hides the widget for everyone who hasn't chosen, but not in the admin's own settings",
         %{admin_conn: admin_conn, admin: admin, conn: conn, user: user} do
      %{key: key, widget: widget} = List.last(shown(user))

      assert to_string(widget.module) in dashboard_order(conn)

      {:ok, view, _html} = live(admin_conn, @instance_settings)
      remove(view, key)

      refute to_string(widget.module) in dashboard_order(conn)

      assert Bonfire.Common.Settings.get(
               [Bonfire.Web.Views.DashboardLive, :include, key],
               :unset,
               current_user: admin,
               one_scope_only: true
             ) == :unset,
             "the instance page must not write the admin's own settings"
    end

    test "a second change there is saved too, not reverted", %{
      admin_conn: admin_conn,
      conn: conn,
      user: user
    } do
      [first, second | _] = shown(user)

      {:ok, view, _html} = live(admin_conn, @instance_settings)
      remove(view, first.key)
      remove(view, second.key)

      order = dashboard_order(conn)
      refute to_string(first.widget.module) in order, "the first change was not kept"
      refute to_string(second.widget.module) in order, "the second change was not kept"

      {:ok, view, _html} = live(admin_conn, @instance_settings)
      refute to_string(first.key) in row_ids(view, @main_area)
      refute to_string(second.key) in row_ids(view, @main_area)
    end

    test "its rows show the instance's widgets, not the admin's own", %{
      admin_conn: admin_conn,
      admin: admin,
      user: user
    } do
      %{key: key} = List.last(shown(user))

      {:ok, _} =
        Bonfire.Common.Settings.put([Bonfire.Web.Views.DashboardLive, :include, key], false,
          current_user: admin
        )

      {:ok, view, _html} = live(admin_conn, @instance_settings)

      assert to_string(key) in row_ids(view, @main_area)
    end

    # case 3
    test "adding a widget from Add to sidebar there adds it for a member who hasn't chosen, but not to the admin's own dashboard",
         %{admin_conn: admin_conn, admin: admin, conn: conn} do
      Process.put([:bonfire, Bonfire.Web.Views.DashboardLive, :widgets],
        main: [:suggested_profiles],
        sidebar: [:community_rules]
      )

      {:ok, view, _html} = live(admin_conn, @instance_settings)

      open_add(view, "sidebar")
      add(view, "mods", "sidebar")

      assert List.last(row_ids(view, @sidebar_area)) == "mods"
      assert "mods" in area_widget_ids(conn, "[data-id=secondary_sidebar_widgets]")

      assert Bonfire.Common.Settings.get(
               [Bonfire.Web.Views.DashboardLive, :include, :mods],
               :unset,
               current_user: admin,
               one_scope_only: true
             ) == :unset,
             "the instance page must not write the admin's own settings"
    end

    # case 4
    test "dragging a row there moves the widget for everyone who hasn't chosen, but a member's own order still wins",
         %{admin_conn: admin_conn, admin: admin, conn: conn, user: user} do
      [first, second | _] = shown(user)
      first_module = to_string(first.widget.module)
      second_module = to_string(second.widget.module)

      assert [^first_module, ^second_module | _] = dashboard_order(conn)

      {:ok, view, _html} = live(admin_conn, @instance_settings)
      [first_id, second_id | rest] = row_ids(view, @main_area)
      drop(view, @main_area, second_id, @main_area, [second_id, first_id | rest])

      assert Bonfire.Common.Settings.get(@order_keys, %{}, :instance) != %{},
             "the move is saved as the instance's order"

      assert Bonfire.Common.Settings.get(@order_keys, %{},
               current_user: admin,
               one_scope_only: true
             ) == %{},
             "the instance page must not write the admin's own order"

      assert [^second_module, ^first_module | _] = dashboard_order(conn)

      # the member puts it back for themselves
      {:ok, own, _html} = live(conn, @settings)
      [own_first, own_second | own_rest] = row_ids(own, @main_area)
      drop(own, @main_area, own_second, @main_area, [own_second, own_first | own_rest])

      assert [^first_module, ^second_module | _] = dashboard_order(conn)
    end

    # widget-order-mismatch: an admin's order is only a default, a member's own order wins on /dashboard too
    test "a member's own order wins over the instance's on /dashboard",
         %{admin: admin, conn: conn, user: user} do
      keys = Enum.map(shown(user), &Bonfire.UI.Common.WidgetsLive.order_key(&1.widget))
      [first, second | rest] = keys

      {:ok, _} =
        Bonfire.Common.Settings.LiveHandler.save_widget_order(
          :dashboard_main_widgets,
          Enum.reverse(keys),
          current_user: admin,
          scope: :instance
        )

      # partial and naming a widget no longer offered, as an order saved a while ago is
      {:ok, _} =
        Bonfire.Common.Settings.LiveHandler.save_widget_order(
          :dashboard_main_widgets,
          [second, Bonfire.UI.Me.WidgetInstanceFactsLive, first | Enum.drop(rest, -1)],
          current_user: user
        )

      {first, second} = {to_string(first), to_string(second)}
      assert [^second, ^first | _] = dashboard_order(conn)
    end

    # case 5
    test "someone who isn't an admin can't change the instance's widgets", %{
      conn: conn,
      user: user
    } do
      %{key: key} = List.last(shown(user))

      # the page itself is refused to a member (`Bonfire.UI.Me.InstanceSettings`, `dashboard` needs an instance role)
      assert {:error, {:redirect, %{to: "/error/unauthorized"}}} = live(conn, @instance_settings)

      # the handler itself, as the instance page sets it up: `Settings.put/3` refuses instance scope to a non-admin by raising (the page's event wrapper turns that into an error message)
      socket = %Phoenix.LiveView.Socket{
        assigns: %{
          __context__: %{current_user: user},
          __changed__: %{},
          flash: %{},
          widgets_place: Bonfire.Web.Views.DashboardLive,
          widgets_scope: :instance,
          widgets_for_guests: false
        }
      }

      assert_raise Bonfire.Fail, fn ->
        Bonfire.UI.Common.Widgets.LiveHandler.handle_event(
          "remove",
          %{"id" => to_string(key)},
          socket
        )
      end

      assert Bonfire.Common.Settings.get(
               [Bonfire.Web.Views.DashboardLive, :include, key],
               :unset,
               :instance
             ) == :unset
    end

    test "the instance settings nav links to it", %{admin_conn: admin_conn} do
      {:ok, view, _html} = live(admin_conn, "/settings/instance/configuration")

      assert has_element?(view, "a[href='#{@instance_settings}']", "Widgets")

      # the About settings had their own Spotlight and groups toggles, writing the same keys as the homepage's widget rows
      {:ok, view, _html} = live(admin_conn, "/settings/instance/about")

      assert has_element?(
               view,
               "[data-role=homepage_widgets_link][href='#{@instance_settings}?place=home']"
             )

      refute has_element?(view, "input[name*='HomeLive'][name*='instance_pinned']")
    end

    test "it has a tab for the homepage, which only offers widgets visitors can see", %{
      admin_conn: admin_conn
    } do
      {:ok, view, _html} = live(admin_conn, @instance_settings)

      assert has_element?(view, "#{@main_area} [data-widget-id=trending_discussions]")
      assert has_element?(view, "#{@sidebar_area} [data-widget-id=community_rules]")
      assert has_element?(view, "a[href='#{@instance_settings}?place=home']", "Homepage")

      {:ok, view, _html} = live(admin_conn, "#{@instance_settings}?place=home")

      # one area, as the homepage has: rows, and the rest in its Add sheet
      refute has_element?(view, @sidebar_area)
      open_add(view, "main")

      assert has_element?(view, "#{@main_area} [data-widget-id=welcome]") or
               has_element?(view, "[data-role=add_widget][data-widget-id=welcome]")

      refute has_element?(view, "[data-widget-id=trending_discussions]")
    end

    test "an admin writes a custom widget there, which goes on the homepage, and visitors see it", %{
      admin_conn: admin_conn
    } do
      Process.put([:bonfire, Bonfire.Web.Views.HomeLive, :widgets], main: [])

      {:ok, view, _html} = live(admin_conn, "#{@instance_settings}?place=home")

      # the form is at the end of the main area's Add sheet
      open_add(view, "main")
      assert has_element?(view, "[data-role=custom_widget]", "Write your own")

      write_custom(
        view,
        "Start here",
        "Hello **visitors**\n\n![Our garden](https://example.local/garden.png)"
      )

      assert [%{name: "Start here", id: id}] = Bonfire.UI.Common.Widgets.custom()

      # written from the area's Add sheet, so it's already there
      assert List.last(row_ids(view, @main_area)) == to_string(id)

      Phoenix.ConnTest.build_conn()
      |> get_conn_render("/")
      |> assert_has("#home_main_widgets strong", text: "visitors")
      # markdown images, by URL, as the form has no upload
      |> assert_has(
        "#home_main_widgets img[src='https://example.local/garden.png'][alt='Our garden']"
      )
    end

    test "an admin writes two custom widgets, edits one and deletes the other", %{
      admin_conn: admin_conn
    } do
      Process.put([:bonfire, Bonfire.Web.Views.HomeLive, :widgets], main: [])
      {:ok, view, _html} = live(admin_conn, "#{@instance_settings}?place=home")

      open_add(view, "main")
      # names an existing atom, which an undeclared setting would be saved as
      write_custom(view, "rules", "Be kind")
      open_add(view, "main")
      write_custom(view, "", "Say **hello**")

      assert %{"rules" => rules, "Say hello" => hello} =
               Map.new(Bonfire.UI.Common.Widgets.custom(), &{&1.name, &1.id})

      # one that's on no page can be edited and deleted from the Add sheet
      remove(view, hello)
      open_add(view, "main")

      assert has_element?(view, "#add_widget_row_main_#{hello}-edit [data-role=open_modal]")

      # deleting asks again there, as it does in a widget's options
      view
      |> element("#add_widget_row_main_#{hello}-delete [data-role=open_modal]")
      |> render_click()

      assert has_element?(view, "[data-role=delete_custom_widget]", "Delete Say hello")
      assert length(Bonfire.UI.Common.Widgets.custom()) == 2

      open_add(view, "main")
      add(view, hello, "main")
      open_options(view, rules)

      assert has_element?(view, "[data-role=custom_widget_form] input[name=title][value=rules]")
      assert has_element?(view, "[data-role=custom_widget_form] textarea[name=text]", "Be kind")
      write_custom(view, "Our rules", "Be **very** kind")

      assert has_element?(view, "#{@main_area} li[data-widget-id=#{rules}]", "Our rules")

      # as after a restart
      clear_instance_dashboard_settings([[Bonfire.UI.Common.Widgets, :custom]])
      assert Bonfire.UI.Common.Widgets.custom() == []
      Bonfire.Common.Settings.LoadInstanceConfig.load_config()
      assert length(Bonfire.UI.Common.Widgets.custom()) == 2

      open_options(view, hello)

      view
      |> element("[data-role=widget_options] [data-role=delete_custom_widget]")
      |> render_click()

      assert [%{id: ^rules, name: "Our rules"}] = Bonfire.UI.Common.Widgets.custom()
      refute to_string(hello) in row_ids(view, @main_area)

      # and it's gone from the database too
      clear_instance_dashboard_settings([[Bonfire.UI.Common.Widgets, :custom]])
      Bonfire.Common.Settings.LoadInstanceConfig.load_config()
      assert [%{id: ^rules}] = Bonfire.UI.Common.Widgets.custom()

      Phoenix.ConnTest.build_conn()
      |> get_conn_render("/")
      |> assert_has("#home_main_widgets strong", text: "very")
      |> refute_has("#home_main_widgets strong", text: "hello")
    end

    test "a custom widget needs a text, and a title of only spaces counts as none", %{
      admin_conn: admin_conn
    } do
      {:ok, view, _html} = live(admin_conn, "#{@instance_settings}?place=home")

      open_add(view, "main")
      write_custom(view, "Start here", "  ")
      assert Bonfire.UI.Common.Widgets.custom() == []

      # the form is still open, to write the text
      write_custom(view, "  ", "Say **hello**")
      assert [%{name: "Say hello"}] = Bonfire.UI.Common.Widgets.custom()
    end

    test "a widget written from the sidebar's Add sheet goes there, and can't be one only for the main area",
         %{admin_conn: admin_conn} do
      {:ok, view, _html} = live(admin_conn, @instance_settings)

      open_add(view, "sidebar")
      assert has_element?(view, "[data-role=custom_widget_form] option[value=narrow]")
      refute has_element?(view, "[data-role=custom_widget_form] option[value=wide]")
      write_custom(view, "Start here", "Hello")

      assert [%{id: id}] = Bonfire.UI.Common.Widgets.custom()
      assert List.last(row_ids(view, @sidebar_area)) == to_string(id)
      refute to_string(id) in row_ids(view, @main_area)
    end

    test "a member can't write, change or delete a custom widget", %{conn: conn, admin: admin} do
      {:ok, _} =
        Bonfire.UI.Common.Widgets.save_custom("a1", %{title: "Start here", text: "Hello"},
          scope: :instance,
          current_user: admin
        )

      {:ok, view, _html} = live(conn, @settings)
      open_add(view, "main")
      assert has_element?(view, "[data-role=add_widget][data-widget-id=custom_a1]")
      refute has_element?(view, "[data-role=custom_widget_actions]")

      render_hook(view, "Bonfire.UI.Common.Widgets:save_custom", %{
        "slug" => "a1",
        "title" => "Changed",
        "text" => "Changed"
      })

      render_hook(view, "Bonfire.UI.Common.Widgets:delete_custom", %{"slug" => "a1"})
      render_hook(view, "Bonfire.UI.Common.Widgets:save_custom", %{"text" => "Mine"})

      assert [%{name: "Start here", custom: %{text: "Hello"}}] =
               Bonfire.UI.Common.Widgets.custom()
    end

    test "an admin turns off recent activity in the homepage tab, and visitors don't get it", %{
      admin_conn: admin_conn
    } do
      Phoenix.ConnTest.build_conn()
      |> get_conn_render("/")
      |> assert_has("#feed_heading")

      {:ok, view, _html} = live(admin_conn, "#{@instance_settings}?place=home")
      remove(view, "feed")

      Phoenix.ConnTest.build_conn()
      |> get_conn_render("/")
      |> refute_has("#feed_heading")
    end

    test "the homepage tab's refresh button purges the homepage from caches, for admins only", %{
      admin_conn: admin_conn,
      conn: conn
    } do
      Process.register(self(), :widgets_http_purge_test)

      Process.put([:bonfire_common, Bonfire.Common.Cache.HTTPPurge, :adapters], [
        Bonfire.UI.Me.Test.RecordingHTTPPurge
      ])

      {:ok, view, _html} = live(admin_conn, "#{@instance_settings}?place=home")

      view
      |> element("[data-role=refresh_homepage]")
      |> render_click()

      assert_receive {:bust_urls, urls}, 1_000
      assert "/" in urls and "/about" in urls

      # someone who isn't an admin gets no button: the page itself is refused to them (`Bonfire.UI.Me.InstanceSettings`)
      assert {:error, {:redirect, %{to: "/error/unauthorized"}}} =
               live(conn, "#{@instance_settings}?place=home")
    end

    test "the refresh button clears the saved copies of the homepage that guests are served, even with no proxy set up",
         %{admin_conn: admin_conn} do
      # a stand-in for `priv/static/public`, which guests are always served from when a page is saved there
      dir = Path.join(System.tmp_dir!(), "widgets_static_#{System.unique_integer([:positive])}")
      on_exit(fn -> File.rm_rf(dir) end)

      for path <- ["index.html", "about/index.html"] do
        File.mkdir_p!(Path.dirname(Path.join(dir, path)))
        File.write!(Path.join(dir, path), "a homepage saved before the change")
      end

      Process.put(
        [:bonfire_ui_common, Bonfire.UI.Common.StaticGenerator, :output_dir],
        dir
      )

      # only the no-op adapter, as on an instance with no proxy or CDN
      Process.put([:bonfire_common, Bonfire.Common.Cache.HTTPPurge, :adapters], [
        Bonfire.Common.Cache.HTTPPurge.Null
      ])

      {:ok, view, _html} = live(admin_conn, "#{@instance_settings}?place=home")

      view
      |> element("[data-role=refresh_homepage]")
      |> render_click()

      refute File.exists?(Path.join(dir, "index.html"))
      refute File.exists?(Path.join(dir, "about/index.html"))
    end

    test "turning a widget on in the homepage tab shows it to visitors, and leaves the dashboard alone",
         %{admin_conn: admin_conn, user: user} do
      Process.put([:bonfire, Bonfire.Web.Views.HomeLive, :widgets], main: [])

      dashboard_before =
        Enum.map(
          Bonfire.UI.Common.Widgets.for_place({Bonfire.Web.Views.DashboardLive, :main}, user),
          & &1.id
        )

      refute :community_links in Enum.map(
               Bonfire.UI.Common.Widgets.for_place({Bonfire.Web.Views.HomeLive, :main}, nil),
               & &1.id
             )

      {:ok, view, _html} = live(admin_conn, "#{@instance_settings}?place=home")
      open_add(view, "main")
      add(view, "community_links", "main")

      assert :community_links in Enum.map(
               Bonfire.UI.Common.Widgets.for_place({Bonfire.Web.Views.HomeLive, :main}, nil),
               & &1.id
             )

      assert Enum.map(
               Bonfire.UI.Common.Widgets.for_place(
                 {Bonfire.Web.Views.DashboardLive, :main},
                 user
               ),
               & &1.id
             ) == dashboard_before
    end

    test "it has a tab for About, where an admin changes its main area and its sidebar", %{
      admin_conn: admin_conn,
      conn: conn
    } do
      Process.put([:bonfire, Bonfire.Web.Views.AboutLive, :widgets],
        main: [:mods, :community_links],
        sidebar: [:popular_topics]
      )

      Process.put([:bonfire, :ui, :theme, :instance_welcome, :links], [
        {"Community handbook", "https://example.org/handbook"}
      ])

      sidebar = "[data-id=secondary_sidebar_widgets]"
      links = "#about-page [data-widget-id=community_links]"

      conn
      |> visit("/about")
      |> assert_has("#{sidebar} [data-widget-id=popular_topics]")
      |> refute_has("#{sidebar} [data-widget-id=recent_users]")

      {:ok, view, _html} = live(admin_conn, @instance_settings)
      assert has_element?(view, "a[href='#{@instance_settings}?place=about']", "About")

      {:ok, view, _html} = live(admin_conn, "#{@instance_settings}?place=about")

      assert row_ids(view, @main_area) == ["mods", "community_links"]
      assert row_ids(view, @sidebar_area) == ["popular_topics"]

      # a widget sits in one area only, so one that's on the page isn't offered for the other
      open_add(view, "sidebar")

      refute has_element?(
               view,
               "[data-role=add_widget][data-widget-id=community_links]"
             )

      add(view, "recent_users", "sidebar")
      remove(view, "popular_topics")

      # moved to the sidebar: off the main area, for members and visitors
      Phoenix.ConnTest.build_conn()
      |> get_conn_render("/about?cache=skip")
      |> assert_has(links)

      drop(view, @main_area, "community_links", @sidebar_area, [
        "community_links",
        "recent_users"
      ])

      conn
      |> visit("/about")
      |> assert_has("#{sidebar} [data-widget-id=community_links]", count: 1)
      |> assert_has("#{sidebar} [data-widget-id=recent_users]")
      |> refute_has("#{sidebar} [data-widget-id=popular_topics]")
      |> refute_has(links)

      Phoenix.ConnTest.build_conn()
      |> get_conn_render("/about?cache=skip")
      |> assert_has("#about-page")
      |> refute_has(links)
    end
  end

  describe "choices" do
    test "a key nobody declares is skipped", %{me: me} do
      Process.put([:bonfire, Bonfire.Web.Views.DashboardLive, :widgets],
        main: [:no_such_widget, :suggested_profiles]
      )

      assert [%{key: :suggested_profiles}] = shown(me)
    end

    test "widgets for signed-in people are not offered to guests" do
      refute Enum.any?(options(nil), &(&1.key == :trending_discussions))
    end
  end

  describe "embed codes" do
    @instance_settings "/settings/instance/dashboard"

    setup do
      account = fake_account!()
      {:ok, admin_conn: conn(user: fake_admin!(account), account: account)}
    end

    test "a widget's options offer its snippet, with the theme picked", %{
      admin_conn: admin_conn,
      me: me
    } do
      %{key: key} =
        Enum.find(shown(me), &Bonfire.UI.Common.Widgets.embeddable(&1.key)) ||
          flunk("no embeddable widget on the dashboard")

      {:ok, view, _html} = live(admin_conn, @instance_settings)
      open_options(view, key)

      assert view |> element("[data-role=widget-embed-snippet]") |> render() =~
               "data-widget=&quot;#{key}&quot;"

      view |> element("[data-role=widget-embed] form") |> render_change(%{"theme" => "dark"})

      assert view |> element("[data-role=copy-widget-embed]") |> render() =~ "data-theme"
    end

    test "for a widget only signed-in people can see, the options say why there is none", %{
      admin_conn: admin_conn,
      me: me
    } do
      %{key: key} =
        Enum.find(shown(me), &is_nil(Bonfire.UI.Common.Widgets.embeddable(&1.key))) ||
          flunk("no members-only widget on the dashboard")

      {:ok, view, _html} = live(admin_conn, @instance_settings)
      open_options(view, key)

      assert has_element?(view, "[data-role=widget-embed-disabled]", "only members can see it")
      refute has_element?(view, "[data-role=widget-embed-snippet]")
    end

    test "a person's own dashboard settings offer none", %{conn: conn, me: me} do
      {:ok, view, _html} = live(conn, @settings)
      open_options(view, hd(shown(me)).key)

      assert has_element?(
               view,
               "[data-role=widget_options] [data-role=remove_widget]",
               "Remove from the dashboard"
             )

      refute has_element?(view, "[data-role=widget-embed], [data-role=widget-embed-disabled]")
    end
  end
end
