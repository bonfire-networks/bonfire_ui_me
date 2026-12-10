defmodule Bonfire.UI.Me.SettingsSidebarTest do
  @moduledoc "The settings sidebars: lists a screen reader can count (each collapsible group's links in their own list, never straight inside `<details>`), links to the declared settings pages the viewer can open, and a search form."
  use Bonfire.UI.Me.ConnCase, async: true
  @moduletag :ui

  setup do
    account = fake_account!()
    {:ok, account: account}
  end

  test "the user settings sidebar has no list item directly inside a group", %{account: account} do
    conn(user: fake_user!(account), account: account)
    |> visit("/settings")
    |> assert_has("details > summary")
    |> refute_has("details > li")
  end

  test "the instance settings sidebar has no list item directly inside a group", %{
    account: account
  } do
    conn(user: fake_admin!(account), account: account)
    |> visit("/settings/instance")
    |> assert_has("details > summary")
    |> refute_has("details > li")
  end

  describe "settings pages links" do
    test "the user sidebar links to the declared pages with settings at user scope", %{
      account: account
    } do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings")
      |> assert_has("[data-role=settings_pages] a[href='/settings/user/appearance']")
      |> assert_has("[data-role=settings_pages] a[href='/settings/user/discussions']")
      # instance-only settings, so its user page would be empty
      |> refute_has("[data-role=settings_pages] a[href='/settings/user/registration']")
      |> click_link("[data-role=settings_pages] a", "Appearance")
      |> assert_path("/settings/user/appearance")
    end

    test "an admin's instance sidebar links to the instance-only pages", %{account: account} do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance")
      |> assert_has("[data-role=settings_pages] a[href='/settings/instance/registration']")
      |> assert_has("[data-role=settings_pages] a[href='/settings/instance/media']")
    end

    test "every page a moderator's instance sidebar links to opens for them", %{account: account} do
      moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))
      conn = conn(user: moderator, account: account)

      hrefs =
        visit(conn, "/settings/instance").view
        |> Phoenix.LiveViewTest.render()
        |> Floki.parse_document!()
        |> Floki.attribute("[data-role=settings_pages] a", "href")

      # positive first, so the loop below checks something
      assert hrefs != []

      for href <- hrefs do
        conn
        |> visit(href)
        |> refute_path("/error/unauthorized")
      end
    end
  end

  test "the sidebar search form opens the results for the term", %{account: account} do
    conn(user: fake_user!(account), account: account)
    |> visit("/settings")
    |> within("#sidebar_settings_search_user", fn session ->
      session
      |> fill_in("Search settings", with: "theme")
      |> submit()
    end)
    |> assert_path("/settings/user/search", query_params: %{q: "theme"})
  end
end
