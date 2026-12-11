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
      # `media` has keys of its own (remote media), so it is one page under the "Other" heading, and its two subcategories are sections on it
      |> assert_has("[data-role=settings_pages] a[href='/settings/instance/media']")
      |> refute_has("[data-role=settings_pages] a[href='/settings/instance/upload_limits']")
      |> refute_has("[data-role=settings_pages] a[href='/settings/instance/image_sizes']")
    end

    test "Files & media is a link under the \"Other\" heading, not among the top-level items", %{
      account: account
    } do
      document =
        visit(conn(user: fake_admin!(account), account: account), "/settings/instance").view
        |> Phoenix.LiveViewTest.render()
        |> Floki.parse_document!()

      groups = Floki.find(document, "[data-role=settings_pages] > li > details")

      assert other = Enum.find(groups, &(Floki.text(Floki.find(&1, "summary")) =~ "Other")),
             "no Other heading in the sidebar"

      assert "/settings/instance/media" in Floki.attribute(other, "a", "href")

      top_level = Floki.attribute(document, "[data-role=settings_pages] > li > a", "href")
      refute "/settings/instance/media" in top_level
    end

    test "an admin's Files & media page has remote media, and upload limits and image sizes as sections",
         %{account: account} do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/media")
      |> assert_has("[data-role=generated_settings]", text: "Remote media")
      |> assert_has("[data-role=settings_section] h3", text: "Upload limits")
      |> assert_has("[data-role=settings_section] h3", text: "Image sizes")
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
