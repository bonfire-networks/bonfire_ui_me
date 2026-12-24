defmodule Bonfire.UI.Me.LayoutFeedbackWidgetTest do
  @moduledoc "A flavour puts widgets on every page, in the right sidebar, by listing them in its config, `config :bonfire_ui_common, Bonfire.UI.Common.LayoutLive, widgets: [sidebar: [:wishes]]`, and an admin can turn one off with `[Bonfire.UI.Common.LayoutLive, :include, :wishes]`."
  use Bonfire.UI.Me.ConnCase, async: true
  @moduletag :ui

  setup do
    account = fake_account!()
    me = fake_user!(account)

    # Config.get reads these per test process
    Process.put(
      [:bonfire_ui_common, Bonfire.UI.Common.WidgetFeedbackLive, :url],
      "https://wishes.example.local/form"
    )

    Process.put([:bonfire, :ui, :theme, :instance_welcome, :links], [
      {"Community handbook", "https://example.org/handbook"}
    ])

    # looked up on each page load, so no test gets another's widgets
    keep_for(0)

    {:ok, conn: conn(user: me, account: account), me: me}
  end

  @sidebar "[data-id=secondary_sidebar_widgets]"
  @widget "#{@sidebar} [data-id=widget_feedback] a[href='https://wishes.example.local/form']"
  @links "#{@sidebar} [data-widget-id=community_links]"

  test "shows on a page that sets its own sidebar widgets when the flavour lists it", %{
    conn: conn
  } do
    every_page([:wishes])

    conn
    |> visit("/user")
    |> wait_async()
    |> assert_has(@widget, count: 1)
  end

  test "stays out when the flavour doesn't list it", %{conn: conn} do
    every_page([])

    conn
    |> visit("/user")
    |> wait_async()
    |> refute_has("[data-id=widget_feedback]")
  end

  test "stays out when turned off", %{conn: conn} do
    every_page([:wishes])
    Process.put([:bonfire_ui_common, Bonfire.UI.Common.LayoutLive, :include, :wishes], false)

    conn
    |> visit("/user")
    |> wait_async()
    |> refute_has("[data-id=widget_feedback]")
  end

  test "any other widget the flavour lists shows too", %{conn: conn} do
    every_page([:wishes, :community_links])

    conn
    |> visit("/user")
    |> wait_async()
    |> assert_has(@widget)
    |> assert_has(@links, text: "Community handbook")
  end

  test "turning one off leaves the others", %{conn: conn} do
    every_page([:wishes, :community_links])

    Process.put(
      [:bonfire_ui_common, Bonfire.UI.Common.LayoutLive, :include, :community_links],
      false
    )

    conn
    |> visit("/user")
    |> wait_async()
    |> assert_has(@widget)
    |> refute_has(@links)
  end

  test "a widget that only fits a main area is left out", %{conn: conn} do
    every_page([:intro, :wishes])

    conn
    |> visit("/user")
    |> wait_async()
    |> assert_has(@widget)
    |> refute_has("#{@sidebar} [data-widget-id=intro]")
  end

  test "guests get them too", %{me: me} do
    every_page([:wishes])

    conn()
    |> get_conn_render("/@#{me.character.username}?cache=skip")
    |> assert_has(@widget, count: 1)
  end

  test "the list is kept between page loads, so turning one off shows once it expires", %{
    conn: conn
  } do
    # a list no other test has, as it's kept per list
    every_page([:community_links, :wishes, :mods])
    keep_for(to_timeout(minute: 1))

    conn
    |> visit("/user")
    |> wait_async()
    |> assert_has(@widget)

    Process.put([:bonfire_ui_common, Bonfire.UI.Common.LayoutLive, :include, :wishes], false)

    conn
    |> visit("/user")
    |> wait_async()
    |> assert_has(@widget)

    # control: the same page with nothing kept
    keep_for(0)

    conn
    |> visit("/user")
    |> wait_async()
    |> refute_has("[data-id=widget_feedback]")
  end

  defp keep_for(ms),
    do:
      Process.put(
        [:bonfire_ui_common, Bonfire.UI.Common.LivePlugs.LayoutWidgets, :cache_ttl],
        ms
      )

  defp every_page(ids),
    do: Process.put([:bonfire_ui_common, Bonfire.UI.Common.LayoutLive, :widgets], sidebar: ids)
end
