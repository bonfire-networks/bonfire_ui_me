defmodule Bonfire.UI.Me.InstanceSetupPagesTest do
  @moduledoc "The second page of setting up an instance (`/settings/instance/setup/pages`): the widgets visitors and members see, and the previews of both."
  use Bonfire.UI.Me.ConnCase, async: false

  alias Bonfire.Common.Config
  alias Bonfire.Common.Settings
  alias Bonfire.UI.Common.Widgets
  alias Bonfire.Web.Views.DashboardLive
  alias Bonfire.Web.Views.HomeLive

  doctest Bonfire.UI.Me.InstanceSetupPagesLive

  @page "/settings/instance/setup/pages"
  @home_preview "/settings/instance/site/preview"
  @dashboard_preview "/settings/instance/dashboard/preview"

  # instance-scope settings are mirrored into the global Application env, which the sandbox doesn't roll back (as in `SiteStudioTest`)
  @instance_keys [
    [HomeLive, :include],
    [DashboardLive, :include],
    [DashboardLive, :area],
    [:ui, :widget_order, :home_main_widgets],
    [:ui, :widget_order, :dashboard_main_widgets],
    [:ui, :widget_order, :dashboard_sidebar_widgets]
  ]

  setup do
    clear_instance_settings()
    on_exit(&clear_instance_settings/0)
    # the widgets a flavour shows on every page sit in the same sidebar, under the dashboard's own
    Process.put([:bonfire_ui_common, Bonfire.UI.Common.LayoutLive, :widgets], [])

    account = fake_account!()
    admin = fake_admin!(account)

    {:ok, conn: conn(user: admin, account: account), admin: admin}
  end

  defp clear_instance_settings do
    for keys <- @instance_keys, Config.get(keys, nil) != nil do
      [otp_app | keys] = Config.keys_tree(keys)
      Config.delete(keys, otp_app)
    end
  end

  defp member_conn do
    account = fake_account!()
    conn(user: fake_user!(account), account: account)
  end

  defp open(conn, path \\ @page) do
    {:ok, view, _html} = live(conn, path)
    view
  end

  defp rows(view, area),
    do:
      view
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.find("[data-role=widget_area][data-area=#{area}] li")
      |> Enum.map(
        &(List.first(Floki.attribute(&1, "data-widget-id")) || List.first(Floki.attribute(&1, "data-role")))
      )

  # what the instance shows in an area of a page, by id
  defp shown(place_area, viewer \\ nil),
    do:
      place_area
      |> Widgets.offered(viewer, scope: :instance)
      |> Enum.filter(& &1.included)
      |> Enum.map(&to_string(&1.id))

  defp members(view), do: view |> element("#instance_setup_audience_members") |> render_click()

  test "a member can open neither the page nor the preview of the dashboard" do
    for path <- [@page, @dashboard_preview] do
      assert member_conn() |> get(path) |> redirected_to()
    end
  end

  test "it lists what visitors see, and what members start with on the other tab", %{
    conn: conn,
    admin: admin
  } do
    view = open(conn)
    assert has_element?(view, "[role=progressbar][aria-valuenow='2'][aria-valuemax='3']")
    assert has_element?(view, "#instance_setup_audience_visitors[aria-checked=true]")
    assert [_ | _] = rows(view, :main)
    assert rows(view, :main) == shown({HomeLive, :main})
    refute has_element?(view, "[data-area=sidebar]")

    members(view)
    assert_patch(view, @page <> "?for=members")
    assert has_element?(view, "#instance_setup_audience_members[aria-checked=true]")
    assert rows(view, :main) == shown({DashboardLive, :main}, admin)
    assert rows(view, :sidebar) == shown({DashboardLive, :sidebar}, admin)

    # as after a phone reconnects
    assert open(conn, @page <> "?for=members") |> has_element?("[data-area=sidebar]")
  end

  test "a list on its own, without a heading, is named after its page", %{conn: conn} do
    # as in the flavours whose dashboard has no sidebar
    Process.put([:bonfire, DashboardLive, :widgets], main: [:instance_pinned])
    view = open(conn)
    assert has_element?(view, "[data-area=main] ul[aria-label=Homepage]")

    members(view)
    refute has_element?(view, "[data-area=sidebar]")
    assert has_element?(view, "[data-area=main] ul[aria-label=Dashboard]")
  end

  test "a removed widget is gone for visitors, and Undo puts it back where it was", %{conn: conn} do
    view = open(conn)
    [first, second | rest] = before = rows(view, :main)

    view |> element("#widget_row_#{second}_remove") |> render_click()
    assert rows(view, :main) == [first, "removed_widget" | rest]
    refute second in shown({HomeLive, :main})

    view |> element("[data-role=undo_remove_widget]") |> render_click()
    assert rows(view, :main) == before
    assert shown({HomeLive, :main}) == before
  end

  test "Undo takes the first place when the first widget was removed", %{conn: conn} do
    view = open(conn)
    [first | rest] = rows(view, :main)

    view |> element("#widget_row_#{first}_remove") |> render_click()
    assert rows(view, :main) == ["removed_widget" | rest]
  end

  test "removing another widget brings a new Undo, which takes the focus as the first did", %{conn: conn} do
    view = open(conn)
    [first, second | _] = rows(view, :main)

    # the browser runs `phx-mounted` once per element, and takes one with the same id for the same element
    [undo, next_undo] =
      for id <- [first, second] do
        view |> element("#widget_row_#{id}_remove") |> render_click()
        html = view |> element("[data-role=undo_remove_widget]") |> render() |> Floki.parse_fragment!()
        assert [focus] = Floki.attribute(html, "phx-mounted")
        assert focus =~ "[data-role=undo_remove_widget]"
        Floki.attribute(html, "id")
      end

    assert undo != next_undo
  end

  test "visitors get each change right away, without waiting for Continue", %{conn: conn} do
    saved_page = save_guest_homepage()
    view = open(conn)
    [first | _] = rows(view, :main)
    assert File.exists?(saved_page)

    view |> element("#widget_row_#{first}_remove") |> render_click()
    refute File.exists?(saved_page)
    assert rows(view, :main) |> List.first() == "removed_widget"
  end

  test "a change to the members' dashboard leaves the visitors' saved pages alone", %{conn: conn} do
    saved_page = save_guest_homepage()
    view = open(conn, @page <> "?for=members")
    [first | _] = rows(view, :main)

    view |> element("#widget_row_#{first}_remove") |> render_click()
    assert File.exists?(saved_page)
  end

  test "a moved widget keeps its new place", %{conn: conn} do
    view = open(conn)
    [first, second | rest] = rows(view, :main)
    list = view |> element("[data-area=main] ul") |> render() |> Floki.parse_fragment!()
    [parent] = Floki.attribute(list, "ul", "data-parent")
    [item, next | others] = Floki.attribute(list, "li", "data-item")

    render_hook(view, "Bonfire.UI.Common.Widgets:reorder", %{
      "parent_item" => parent,
      "source_item" => item,
      "target_parent" => parent,
      "target_order" => [next, item | others]
    })

    assert rows(view, :main) == [second, first | rest]
    assert shown({HomeLive, :main}) == [second, first | rest]
  end

  test "changes are the instance's, not the admin's own", %{conn: conn, admin: admin} do
    view = open(conn, @page <> "?for=members")
    [first | _] = rows(view, :main)
    view |> element("#widget_row_#{first}_remove") |> render_click()

    assert Settings.get([DashboardLive, :include, String.to_existing_atom(first)], nil, scope: :instance) == false
    refute first in shown({DashboardLive, :main}, admin)
  end

  test "the preview takes the list's place, for either page", %{conn: conn} do
    view = open(conn)
    assert has_element?(view, "#instance_setup_preview[role=switch][aria-checked=false]")
    refute has_element?(view, "iframe")

    view |> element("#instance_setup_preview") |> render_click()
    assert_patch(view, @page <> "?preview=true")
    assert has_element?(view, "#instance_setup_preview[aria-checked=true]")
    # inert until the hook has guarded it (`test/js/site_studio_preview_hooks_test.mjs`)
    assert has_element?(view, "[data-view-only] iframe[inert][title][src='#{@home_preview}?empty_widgets=true']")
    refute has_element?(view, "#widget_rows")

    members(view)
    assert_patch(view, @page <> "?for=members&preview=true")
    assert has_element?(view, "[data-view-only] iframe[inert][title][src='#{@dashboard_preview}']")

    view |> element("#instance_setup_preview") |> render_click()
    assert has_element?(view, "#widget_rows [data-area=sidebar]")
  end

  test "an empty widget keeps its place in this preview only, with when it will show", %{conn: conn} do
    note = "[data-widget-id=instance_pinned][data-previews-empty] > [data-empty-note]"

    conn
    |> get_conn_render(@home_preview <> "?empty_widgets=true")
    |> assert_has(note, text: "Shows once you pin a post")

    conn |> get_conn_render(@home_preview) |> refute_has("[data-empty-note]")
    build_conn() |> get_conn_render("/") |> refute_has("[data-empty-note]")
  end

  test "the dashboard's preview is the instance's, with nothing to edit", %{conn: conn, admin: admin} do
    # the admin hid a widget from their own dashboard
    [first | _] = shown({DashboardLive, :main}, admin)

    {:ok, _} =
      Settings.put([DashboardLive, :include, String.to_existing_atom(first)], false, current_user: admin)

    session = get_conn_render(conn, @dashboard_preview)

    for id <- shown({DashboardLive, :main}, admin) do
      assert_has(session, "[data-widget-id='#{id}']")
    end

    session
    |> assert_has("[data-empty-note]")
    # the nav's items go through the same component
    |> refute_has("[data-previews-empty]:not([data-widget-id])")
    |> refute_has("#instance_setup_steps")
    |> refute_has("[data-role=widgets_edit_bar]")
    |> refute_has("[data-role=widget-edit-controls]")
  end

  test "the dashboard's preview is in the instance's order, not the admin's own", %{conn: conn, admin: admin} do
    areas = [main: "#dashboard_main_widgets", sidebar: "#dashboard_sidebar_widgets"]

    for {area, _list} <- areas do
      place = {DashboardLive, area}
      widgets = Widgets.offered(place, admin, scope: :instance)
      {:ok, _} = Widgets.save_order(place, Enum.reverse(widgets), current_user: admin)
    end

    page = conn |> get(@dashboard_preview) |> html_response(200) |> Floki.parse_document!()

    for {area, list} <- areas do
      expected = shown({DashboardLive, area}, admin)
      # or the order would say nothing
      assert length(expected) > 1

      assert page |> Floki.find("#{list} > li[data-widget-id]") |> Enum.flat_map(&Floki.attribute(&1, "data-widget-id")) ==
               expected
    end
  end

  test "each setup page says how far along it is, and all but the last can be skipped", %{conn: conn} do
    for {path, step} <- [{"", 1}, {"/pages", 2}, {"/invite", 3}] do
      view = open(conn, "/settings/instance/setup" <> path)

      assert has_element?(view, "[role=progressbar][aria-valuenow='#{step}'][aria-valuemax='3']")
      assert has_element?(view, "a[aria-label=Back]") == step > 1
      assert has_element?(view, "[data-role=skip_instance_setup]") == step < 3
    end
  end

  test "it is between the first choices and the invite, and can be left by either button", %{conn: conn} do
    for button <- ["continue", "skip"] do
      view = open(conn)
      assert has_element?(view, "#instance_setup_pages_back[href='/settings/instance/setup']")
      view |> element("#instance_setup_pages_#{button}") |> render_click()
      assert_redirect(view, "/settings/instance/setup/invite")
    end

    assert conn |> open("/settings/instance/setup/invite") |> has_element?("#instance_setup_back[href='#{@page}']")
  end
end
