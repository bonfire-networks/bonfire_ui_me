defmodule Bonfire.UI.Me.DashboardEditModeTest do
  @moduledoc "Edit mode: a member changes their dashboard's widgets on the dashboard itself, and the settings page shows the same choices."
  use Bonfire.UI.Me.ConnCase, async: false

  @keys [:bonfire, Bonfire.Web.Views.DashboardLive, :widgets]
  @settings "/settings/user/dashboard"
  @main "[data-id=dashboard_main]"
  @sidebar "[data-id=secondary_sidebar_widgets]"

  setup do
    Process.put(@keys,
      main: [:suggested_profiles, :instance_pinned],
      sidebar: [:community_rules, :mods, :trending_links]
    )

    # the widgets a flavour shows on every page sit in the same sidebar, under the dashboard's own
    Process.put([:bonfire_ui_common, Bonfire.UI.Common.LayoutLive, :widgets], [])

    account = fake_account!()
    me = fake_user!(account)

    {:ok, conn: conn(user: me, account: account), me: me}
  end

  # the ids of the widgets in an area of a rendered dashboard, in order
  defp area_ids(html, area_selector) do
    html
    |> Floki.parse_document!()
    |> Floki.find("#{area_selector} [data-widget-id]")
    |> Enum.flat_map(&Floki.attribute(&1, "data-widget-id"))
  end

  defp fresh_area_ids(conn, area_selector) do
    {:ok, _view, html} = live(conn, "/dashboard")
    area_ids(html, area_selector)
  end

  # an area's draggable list on the dashboard: its `data-parent` and the `data-item` of each widget, as the Draggable hook reads them
  defp list(html, area_selector) do
    [list] =
      html |> Floki.parse_document!() |> Floki.find("#{area_selector} ul[phx-hook=Draggable]")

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

  # what the Draggable hook sends on a drop
  defp drop(view, area_selector, event, params) do
    view
    |> element("#{area_selector} ul[phx-hook=Draggable]")
    |> render_hook(event, params)
  end

  # guests don't get the dashboard (they're sent to log in), so they're checked on the guest homepage
  test "a member has a Customize button under the sidebar widgets, a guest doesn't", %{
    conn: conn
  } do
    {:ok, _view, html} = live(conn, "/dashboard")
    assert html =~ ~s(data-role="customize_widgets")

    {:ok, _view, html} = live(Phoenix.ConnTest.build_conn(), "/")
    refute html =~ ~s(data-role="customize_widgets")
  end

  test "each widget's edit mode tile sketches the shape its declaration names", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/dashboard")

    assert has_element?(
             view,
             "[data-widget-id=mods] [data-role=widget-skeleton][data-shape=people]"
           )

    assert has_element?(
             view,
             "[data-widget-id=community_rules] [data-role=widget-skeleton][data-shape=list]"
           )
  end

  test "removing a widget takes it off that member's dashboard only, and settings shows it off",
       %{conn: conn} do
    other_account = fake_account!()
    other_conn = conn(user: fake_user!(other_account), account: other_account)

    {:ok, view, _html} = live(conn, "/dashboard")

    view |> element("[data-role=remove_widget][phx-value-id=mods]") |> render_click()

    refute "mods" in area_ids(render(view), @sidebar)
    refute "mods" in fresh_area_ids(conn, @sidebar)
    assert "community_rules" in fresh_area_ids(conn, @sidebar)
    assert "mods" in fresh_area_ids(other_conn, @sidebar)

    {:ok, settings, _html} = live(conn, @settings)
    refute has_element?(settings, "[data-role=widget_area] [data-widget-id=mods]")

    settings
    |> element("[data-area=sidebar] #add_widget_row_sidebar [data-role=open_modal]")
    |> render_click()

    assert has_element?(settings, "[data-role=add_widget][data-widget-id=mods]")
  end

  test "Undo in the edit bar puts a removed widget back where it was", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/dashboard")
    before = fresh_area_ids(conn, @sidebar)

    view |> element("[data-role=remove_widget][phx-value-id=mods]") |> render_click()
    assert has_element?(view, "[data-role=widgets_edit_bar]", "Moderators")

    view |> element("[data-role=undo_remove_widget]") |> render_click()

    assert area_ids(render(view), @sidebar) == before
    assert fresh_area_ids(conn, @sidebar) == before
    refute has_element?(view, "[data-role=undo_remove_widget]")
  end

  test "the sidebar's Add slot lists only the widgets not on the dashboard that fit the sidebar, and adding one puts it last there",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/dashboard")

    view
    |> element("[data-role=add_widgets][data-area=sidebar] [data-role=open_modal]")
    |> render_click()

    assert has_element?(view, "[data-role=add_widget_card][data-widget-id=recent_users]")

    assert has_element?(
             view,
             "[data-role=add_widget_card][data-widget-id=recent_users]",
             "Recently joined"
           )

    refute has_element?(view, "[data-role=add_widget_card][data-widget-id=mods]")
    refute has_element?(view, "[data-role=add_widget_card][data-widget-id=suggested_profiles]")
    # the Introduction is for the main area only
    refute has_element?(view, "[data-role=add_widget_card][data-widget-id=intro]")

    view
    |> element("[data-role=add_widget][phx-value-id=recent_users][phx-value-area=sidebar]")
    |> render_click()

    assert List.last(area_ids(render(view), @sidebar)) == "recent_users"
    assert List.last(fresh_area_ids(conn, @sidebar)) == "recent_users"
  end

  test "dragging a widget within the main area saves the order, and settings shows it", %{
    conn: conn
  } do
    {:ok, view, html} = live(conn, "/dashboard")
    assert ["suggested_profiles", "instance_pinned"] = area_ids(html, @main)

    %{parent: parent, event: event, items: items} = list(html, @main)
    swapped = [items["instance_pinned"], items["suggested_profiles"]]

    drop(view, @main, event, %{
      "old_index" => 1,
      "new_index" => 0,
      "parent_item" => parent,
      "source_item" => items["instance_pinned"],
      "target_parent" => parent,
      "target_order" => swapped
    })

    assert ["instance_pinned", "suggested_profiles"] == fresh_area_ids(conn, @main)

    {:ok, settings, _html} = live(conn, @settings)

    assert ["instance_pinned", "suggested_profiles"] ==
             settings
             |> render()
             |> area_ids("[data-role=widget_area][data-area=main]")
  end

  test "a sidebar widget dragged into the main area moves there, and one too wide for the sidebar goes back",
       %{conn: conn} do
    {:ok, view, html} = live(conn, "/dashboard")
    main = list(html, @main)
    sidebar = list(html, @sidebar)

    # Moderators fits either area
    drop(view, @sidebar, sidebar.event, %{
      "old_index" => 1,
      "new_index" => 1,
      "parent_item" => sidebar.parent,
      "source_item" => sidebar.items["mods"],
      "target_parent" => main.parent,
      "target_order" => [
        main.items["suggested_profiles"],
        sidebar.items["mods"],
        main.items["instance_pinned"]
      ]
    })

    assert ["suggested_profiles", "mods", "instance_pinned"] == fresh_area_ids(conn, @main)
    refute "mods" in fresh_area_ids(conn, @sidebar)

    # the Spotlight is only for the main area
    {:ok, view, html} = live(conn, "/dashboard")
    main = list(html, @main)
    sidebar = list(html, @sidebar)
    sidebar_before = area_ids(html, @sidebar)

    drop(view, @main, main.event, %{
      "old_index" => 2,
      "new_index" => 0,
      "parent_item" => main.parent,
      "source_item" => main.items["instance_pinned"],
      "target_parent" => sidebar.parent,
      "target_order" => [main.items["instance_pinned"] | Map.values(sidebar.items)]
    })

    # the hook puts it back when told the drop was refused
    assert_reply(view, %{refused: true})
    assert "instance_pinned" in fresh_area_ids(conn, @main)
    assert fresh_area_ids(conn, @sidebar) == sidebar_before
  end

  test "a move that can't be saved is refused, so the widget goes back, with a message", %{conn: conn} do
    {:ok, view, html} = live(conn, "/dashboard")
    %{parent: parent, event: event, items: items} = list(html, @main)
    before = area_ids(html, @main)

    Repatch.patch(Bonfire.Common.Settings, :put, [mode: :shared], fn _keys, _value, _opts ->
      {:error, :not_saved}
    end)

    drop(view, @main, event, %{
      "old_index" => 1,
      "new_index" => 0,
      "parent_item" => parent,
      "source_item" => items["instance_pinned"],
      "target_parent" => parent,
      "target_order" => [items["instance_pinned"], items["suggested_profiles"]]
    })

    # without it the hook takes the move as done, and says so to a screen reader
    assert_reply(view, %{refused: true})
    assert render(view) =~ "Could not move the widget"
    assert fresh_area_ids(conn, @main) == before
  end

  test "a refused drop keeps the Undo of a widget removed just before", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/dashboard")
    view |> element("[data-role=remove_widget][phx-value-id=mods]") |> render_click()

    html = render(view)
    main = list(html, @main)
    sidebar = list(html, @sidebar)

    # the Spotlight is only for the main area
    drop(view, @main, main.event, %{
      "old_index" => 1,
      "new_index" => 0,
      "parent_item" => main.parent,
      "source_item" => main.items["instance_pinned"],
      "target_parent" => sidebar.parent,
      "target_order" => [main.items["instance_pinned"] | Map.values(sidebar.items)]
    })

    assert has_element?(view, "[data-role=undo_remove_widget]")
  end

  test "dragging a widget keeps the Undo of a widget removed just before", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/dashboard")
    view |> element("[data-role=remove_widget][phx-value-id=mods]") |> render_click()

    %{parent: parent, event: event, items: items} = list(render(view), @main)

    drop(view, @main, event, %{
      "old_index" => 1,
      "new_index" => 0,
      "parent_item" => parent,
      "source_item" => items["instance_pinned"],
      "target_parent" => parent,
      "target_order" => [items["instance_pinned"], items["suggested_profiles"]]
    })

    assert has_element?(view, "[data-role=undo_remove_widget]")
  end

  test "a widget can be dragged into a sidebar that has none left", %{conn: conn} do
    Process.put(@keys, main: [:suggested_profiles, :mods], sidebar: [:community_rules])

    {:ok, view, _html} = live(conn, "/dashboard")
    view |> element("[data-role=remove_widget][phx-value-id=community_rules]") |> render_click()

    html = render(view)
    assert area_ids(html, @sidebar) == []

    # the hook can only drop onto a list that is in the page
    assert has_element?(view, "#{@sidebar} ul[phx-hook=Draggable][data-empty-label]")
    # only an empty area says where to drop
    refute has_element?(view, "#{@main} ul[data-empty-label]")

    main = list(html, @main)
    sidebar = list(html, @sidebar)

    drop(view, @main, main.event, %{
      "old_index" => 1,
      "new_index" => 0,
      "parent_item" => main.parent,
      "source_item" => main.items["mods"],
      "target_parent" => sidebar.parent,
      "target_order" => [main.items["mods"]]
    })

    assert fresh_area_ids(conn, @sidebar) == ["mods"]
    assert fresh_area_ids(conn, @main) == ["suggested_profiles"]
  end

  test "Undo after a drag puts the widget back beside the one it followed", %{conn: conn} do
    Process.put(@keys,
      main: [:suggested_profiles],
      sidebar: [:community_rules, :mods, :trending_links, :recent_users]
    )

    {:ok, view, _html} = live(conn, "/dashboard")
    view |> element("[data-role=remove_widget][phx-value-id=mods]") |> render_click()

    %{parent: parent, event: event, items: items} = list(render(view), @sidebar)

    drop(view, @sidebar, event, %{
      "old_index" => 2,
      "new_index" => 1,
      "parent_item" => parent,
      "source_item" => items["recent_users"],
      "target_parent" => parent,
      "target_order" => [items["community_rules"], items["recent_users"], items["trending_links"]]
    })

    view |> element("[data-role=undo_remove_widget]") |> render_click()

    expected = ["community_rules", "mods", "recent_users", "trending_links"]
    assert area_ids(render(view), @sidebar) == expected
    assert fresh_area_ids(conn, @sidebar) == expected
  end

  test "Done drops a pending Undo, and the widget stays removed", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/dashboard")
    view |> element("[data-role=remove_widget][phx-value-id=mods]") |> render_click()
    assert has_element?(view, "[data-role=undo_remove_widget]")

    view |> element("[data-role=widgets_edit_done]") |> render_click()

    refute has_element?(view, "[data-role=undo_remove_widget]")
    refute "mods" in fresh_area_ids(conn, @sidebar)
  end

  test "adding a widget to an area it doesn't fit says so", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/dashboard")

    # as from a sheet rendered before the widget stopped fitting: the Introduction is for the main area only
    html =
      render_click(view, "Bonfire.UI.Common.Widgets:add", %{"id" => "intro", "area" => "sidebar"})

    assert html =~ "This widget can&#39;t be added there any more."
    refute "intro" in fresh_area_ids(conn, @sidebar)
  end

  test "choosing the Spotlight's layout in edit mode names it on the tile's chip", %{conn: conn} do
    Process.put(@keys, main: [:instance_pinned], sidebar: [:community_rules])

    conn
    |> visit("/dashboard")
    |> within("[data-widget-id=instance_pinned] [data-role=widget-edit-controls]", fn session ->
      PhoenixTest.select(session, "select", "Layout", option: "One under the other")
    end)
    |> visit("/dashboard")
    |> assert_has("[data-widget-id=instance_pinned] [data-role=widget-setting-chip]",
      text: "One under the other"
    )
  end

  test "changing the Spotlight's layout from its settings in edit mode saves without a flash",
       %{conn: conn} do
    Process.put(@keys, main: [:instance_pinned], sidebar: [:community_rules])

    {:ok, view, _html} = live(conn, "/dashboard")

    form = "[data-widget-id=instance_pinned] form[id$=-settings-form]"
    assert has_element?(view, "#{form} input[name=_quiet][value=true]")

    view
    |> element(form)
    |> render_change(%{
      "_target" => ["Elixir.Bonfire.UI.Reactions.PinnedCarouselLive", "layout"],
      "Elixir.Bonfire.UI.Reactions.PinnedCarouselLive" => %{"layout" => "stacked"},
      "_quiet" => "true"
    })

    refute render(view) =~ "Settings saved"

    {:ok, view, _html} = live(conn, "/dashboard")

    assert has_element?(
             view,
             "[data-widget-id=instance_pinned] [data-role=widget-setting-chip]",
             "One under the other"
           )
  end

  test "choosing a feed from the Feed widget's settings in edit mode changes the dashboard's feed",
       %{conn: conn, me: me} do
    Process.put(@keys, main: [:feed], sidebar: [:community_rules])

    # a feed no fallback would pick; keep the user the put returns, as settings are preloaded on it
    name = Faker.Lorem.sentence()

    {:ok, _} =
      Bonfire.Common.Settings.put(
        [:bonfire_social, Bonfire.Social.Feeds, :feed_presets, :dashboard_custom],
        %{
          name: name,
          icon: "ph:rss-simple-fill",
          exclude_from_nav: true,
          filters: %{feed_name: :local}
        },
        current_user: me
      )

    conn
    |> visit("/dashboard")
    |> PhoenixTest.select(
      "[data-role=widget-edit-controls] select",
      "Feed shown on the dashboard",
      option: name
    )
    |> visit("/dashboard")
    |> assert_has("[data-id=feed] #feed-tab-dashboard_custom[aria-current=page]")
    # the tile's chip names the chosen feed
    |> assert_has("[data-widget-id=feed] [data-role=widget-setting-chip]", text: name)
  end

  test "Customize is labelled ✨ Customize and its bar has the Layout, Look and Habits tabs",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/dashboard")

    assert has_element?(view, "[data-role=customize_widgets]", "Customize")
    refute has_element?(view, "[data-role=customize_widgets]", "Customize dashboard")

    for tab <- ~w(layout look habits) do
      assert has_element?(view, "#widgets_edit_bar [data-customize-tab-button=#{tab}]")
    end

    for panel <- ~w(look habits) do
      assert has_element?(view, "[data-role=customize_card] [data-customize-panel=#{panel}]")
    end

    refute has_element?(view, "#widgets_edit_bar [data-customize-tab-button=home]")
  end

  test "choosing Dark in Customize's Look tab saves the member's theme and applies it live, and a later choice replaces it",
       %{conn: conn, me: me} do
    {:ok, view, _html} = live(conn, "/dashboard")

    choose = fn mode ->
      view
      |> element("form[data-scope=customize_theme_mode]")
      |> render_change(%{
        "_target" => ["ui", "theme", "preferred"],
        "ui" => %{"theme" => %{"preferred" => mode}}
      })
    end

    choose.("dark")
    assert_push_event(view, "set_theme", _)

    assert to_string(
             Bonfire.Common.Settings.get([:ui, :theme, :preferred], nil,
               current_user: Bonfire.Me.Users.get_current(me.id)
             )
           ) == "dark"

    choose.("light")
    assert_push_event(view, "set_theme", _)

    assert to_string(
             Bonfire.Common.Settings.get([:ui, :theme, :preferred], nil,
               current_user: Bonfire.Me.Users.get_current(me.id)
             )
           ) == "light"
  end

  test "choosing an accent in Customize's Look tab saves it and applies it live", %{
    conn: conn,
    me: me
  } do
    {:ok, view, _html} = live(conn, "/dashboard")

    view
    |> element("form[data-scope=customize_accent]")
    |> render_change(%{
      "_target" => ["ui", "theme", "accent"],
      "ui" => %{"theme" => %{"accent" => "moss"}},
      "_quiet" => "true"
    })

    assert_push_event(view, "set_accent", %{accent: "moss"})

    assert Bonfire.UI.Common.ThemeHelper.accent(%{
             current_user: Bonfire.Me.Users.get_current(me.id)
           }) == "moss"
  end

  test "Customize's Habits tab has its five rows and saves the member's metrics",
       %{conn: conn, me: me} do
    {:ok, view, _html} = live(conn, "/dashboard")

    for form <-
          ~w(customize_autoplay customize_hide_media customize_infinite_scroll customize_activity_counts customize_badge_highlight) do
      assert has_element?(view, "[data-customize-panel=habits] form[data-scope=#{form}]")
    end

    view
    |> element("form[data-scope=customize_activity_counts]")
    |> render_change(%{
      "_target" => ["ui", "show_activity_counts"],
      "ui" => %{"show_activity_counts" => "true"},
      "_quiet" => "true"
    })

    me = Bonfire.Me.Users.get_current(me.id)

    assert Bonfire.Common.Settings.get([:ui, :show_activity_counts], false, current_user: me) ==
             true
  end

  test "Customize's and the widgets' settings forms opt out of form recovery, so a reconnect saves nothing",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/dashboard")

    assert has_element?(view, "form[id^=customize_]")
    refute has_element?(view, "form[id^=customize_]:not([phx-auto-recover=ignore])")

    assert has_element?(view, "form[id$=-settings-form]")
    refute has_element?(view, "form[id$=-settings-form]:not([phx-auto-recover=ignore])")
  end

  test "Look's Use instance defaults puts the typeface back live, without a flash", %{
    conn: conn,
    me: me
  } do
    {inherited_font, _href} = Bonfire.UI.Common.FontHelper.font_for(current_user: me)

    {:ok, _} =
      Bonfire.Common.Settings.put([:ui, :font_family], "Luciole", scope: :user, current_user: me)

    {:ok, view, _html} = live(conn, "/dashboard")

    view |> element("[data-role=customize_reset_look]") |> render_click()

    assert_push_event(view, "set_font", %{font_name: ^inherited_font})
    refute inherited_font == "Luciole"
    refute render(view) =~ "You are now following the instance theme"
  end

  test "deleting Habits settings one after another shows each row inherited again, without a flash",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/dashboard")

    view
    |> element("form[data-scope=customize_activity_counts]")
    |> render_change(%{
      "_target" => ["ui", "show_activity_counts"],
      "ui" => %{"show_activity_counts" => "false"},
      "_quiet" => "true"
    })

    view
    |> element("form[data-scope=customize_hide_media]")
    |> render_change(%{
      "_target" => ["Elixir.Bonfire.UI.Social.Activity.MediaLive", "hide"],
      "Elixir.Bonfire.UI.Social.Activity.MediaLive" => %{"hide" => "true"},
      "_quiet" => "true"
    })

    refute has_element?(
             view,
             "form[data-scope=customize_activity_counts] [data-role=inherited_setting]"
           )

    refute has_element?(
             view,
             "form[data-scope=customize_hide_media] [data-role=inherited_setting]"
           )

    for key <- ["ui:show_activity_counts", "Elixir.Bonfire.UI.Social.Activity.MediaLive:hide"] do
      render_click(view, "Bonfire.Common.Settings:delete", %{
        "keys" => key,
        "scope" => "user",
        "_quiet" => "true"
      })
    end

    assert has_element?(
             view,
             "form[data-scope=customize_activity_counts] [data-role=inherited_setting]"
           )

    assert has_element?(
             view,
             "form[data-scope=customize_hide_media] [data-role=inherited_setting]"
           )

    refute render(view) =~ "Settings saved"
  end

  test "after resetting Habits, saving one row doesn't bring back another the reset cleared",
       %{conn: conn, me: me} do
    {:ok, view, _html} = live(conn, "/dashboard")

    view
    |> element("form[data-scope=customize_hide_media]")
    |> render_change(%{
      "_target" => ["Elixir.Bonfire.UI.Social.Activity.MediaLive", "hide"],
      "Elixir.Bonfire.UI.Social.Activity.MediaLive" => %{"hide" => "true"},
      "_quiet" => "true"
    })

    # what "Use instance defaults" pushes, key by key (`CustomizeCardLive.reset_tab/2`)
    for key <- [
          "Elixir.Bonfire.UI.Social.Activity.MediaLive:autoplay",
          "Elixir.Bonfire.UI.Social.Activity.MediaLive:hide",
          "ui:infinite_scroll",
          "ui:show_activity_counts",
          "Elixir.Bonfire.UI.Common.BadgeCounterLive:highlight"
        ] do
      render_click(view, "Bonfire.Common.Settings:delete", %{
        "keys" => key,
        "scope" => "user",
        "_quiet" => "true"
      })
    end

    view
    |> element("form[data-scope=customize_autoplay]")
    |> render_change(%{
      "_target" => ["Elixir.Bonfire.UI.Social.Activity.MediaLive", "autoplay"],
      "Elixir.Bonfire.UI.Social.Activity.MediaLive" => %{"autoplay" => "true"},
      "_quiet" => "true"
    })

    assert Bonfire.Common.Settings.get([Bonfire.UI.Social.Activity.MediaLive, :autoplay], nil,
             current_user: Bonfire.Me.Users.get_current(me.id)
           ) == true

    assert has_element?(
             view,
             "form[data-scope=customize_hide_media] [data-role=inherited_setting]"
           )

    assert Bonfire.Common.Settings.get([Bonfire.UI.Social.Activity.MediaLive, :hide], nil,
             current_user: Bonfire.Me.Users.get_current(me.id)
           ) in [nil, false]
  end

  describe "Layout's Use instance defaults" do
    @reset "[data-role=customize_reset_layout]"

    test "puts back the instance's widgets, areas and order, and drops a pending Undo", %{
      conn: conn
    } do
      {:ok, view, html} = live(conn, "/dashboard")
      main_before = area_ids(html, @main)
      sidebar_before = area_ids(html, @sidebar)
      main = list(html, @main)
      sidebar = list(html, @sidebar)

      # Moderators moved into the main area, between the two
      drop(view, @sidebar, sidebar.event, %{
        "old_index" => 1,
        "new_index" => 1,
        "parent_item" => sidebar.parent,
        "source_item" => sidebar.items["mods"],
        "target_parent" => main.parent,
        "target_order" => [
          main.items["suggested_profiles"],
          sidebar.items["mods"],
          main.items["instance_pinned"]
        ]
      })

      view |> element("[data-role=remove_widget][phx-value-id=community_rules]") |> render_click()

      # control: the member's layout is saved
      assert fresh_area_ids(conn, @main) == ["suggested_profiles", "mods", "instance_pinned"]
      refute "community_rules" in fresh_area_ids(conn, @sidebar)

      view |> element(@reset) |> render_click()

      assert area_ids(render(view), @main) == main_before
      assert area_ids(render(view), @sidebar) == sidebar_before
      refute has_element?(view, "[data-role=undo_remove_widget]")
      assert fresh_area_ids(conn, @main) == main_before
      assert fresh_area_ids(conn, @sidebar) == sidebar_before
    end

    test "follows a widget the instance turned off, which the member had turned back on", %{
      conn: conn
    } do
      # an admin's instance default, not a `Process.put`, which would beat the member's own choice too. Instance settings are written into the app's config, so it's restored after
      previous = Application.fetch_env(:bonfire, Bonfire.Web.Views.DashboardLive)

      on_exit(fn ->
        case previous do
          {:ok, value} -> Application.put_env(:bonfire, Bonfire.Web.Views.DashboardLive, value)
          :error -> Application.delete_env(:bonfire, Bonfire.Web.Views.DashboardLive)
        end
      end)

      {:ok, _} =
        Bonfire.Common.Settings.put(
          [Bonfire.Web.Views.DashboardLive, :include, :community_rules],
          false,
          scope: :instance,
          current_user: fake_admin!(fake_account!())
        )

      {:ok, view, html} = live(conn, "/dashboard")
      refute "community_rules" in area_ids(html, @sidebar)

      render_click(view, "Bonfire.UI.Common.Widgets:add", %{
        "id" => "community_rules",
        "area" => "sidebar"
      })

      # control: the member's choice beats the instance's
      assert "community_rules" in fresh_area_ids(conn, @sidebar)

      view |> element(@reset) |> render_click()

      refute "community_rules" in area_ids(render(view), @sidebar)
      refute "community_rules" in fresh_area_ids(conn, @sidebar)
    end

    test "keeps the feed the member chose for the Feed widget", %{conn: conn, me: me} do
      Process.put(@keys, main: [:feed], sidebar: [:community_rules])

      # a feed no fallback would pick; keep the user each put returns, as settings are preloaded on it
      {:ok, %{__context__: %{current_user: me}}} =
        Bonfire.Common.Settings.put(
          [:bonfire_social, Bonfire.Social.Feeds, :feed_presets, :dashboard_custom],
          %{
            name: Faker.Lorem.sentence(),
            icon: "ph:rss-simple-fill",
            exclude_from_nav: true,
            filters: %{feed_name: :local}
          },
          current_user: me
        )

      {:ok, _} =
        Bonfire.Common.Settings.put([Bonfire.UI.Social.WidgetFeedLive, :feed], :dashboard_custom,
          current_user: me
        )

      {:ok, view, _html} = live(conn, "/dashboard")
      view |> element(@reset) |> render_click()

      conn
      |> visit("/dashboard")
      |> assert_has("[data-id=feed] #feed-tab-dashboard_custom[aria-current=page]")
    end
  end
end
