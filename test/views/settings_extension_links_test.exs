defmodule Bonfire.UI.Me.SettingsExtensionLinksTest do
  @moduledoc "Extension pages with settings people look for are linked from the sidebar section of their task: Configure Extensions links to them in power user mode only, and the search finds declared keys only."
  use Bonfire.UI.Me.ConnCase, async: true
  @moduletag :ui

  @member [
    {:link, "Notifications", "/settings/user/bonfire_notify"},
    {"Boundaries", "Default boundary", "/settings/user/bonfire_ui_boundaries"}
  ]

  @instance [
    {:link, "Notifications", "/settings/instance/bonfire_notify"},
    {"Boundaries", "Default boundary", "/settings/instance/bonfire_ui_boundaries"},
    {"Feeds & content", "Rules", "/settings/instance/bonfire_community_rules"},
    {"Features", "Pinned groups", "/settings/instance/bonfire_ui_groups"},
    {"Federation", "Federation settings", "/settings/instance/bonfire_federate_activitypub"},
    {:link, "Integrations", "/settings/instance/bonfire_ghost"}
  ]

  # the links whose extension this flavour has: each one's page is named after it
  defp installed(links) do
    Enum.filter(links, fn {_, _, href} ->
      href
      |> Path.basename()
      |> String.to_existing_atom()
      |> Bonfire.Common.Extend.extension_enabled?()
    end)
  end

  setup do
    {:ok, account: fake_account!()}
  end

  # `{section, name, href}` of each page link; a section of one page is that page's link, as `{:link, name, href}`
  defp links(conn, path) do
    document =
      visit(conn, path).view
      |> Phoenix.LiveViewTest.render()
      |> Floki.parse_document!()

    in_sections =
      for section <- Floki.find(document, "[data-role=settings_nav_section]"),
          link <- Floki.find(section, "[data-role=settings_pages_of_heading] a") do
        {section |> Floki.find("summary") |> Floki.text() |> String.trim(),
         link |> Floki.text() |> String.trim(), link |> Floki.attribute("href") |> List.first()}
      end

    direct =
      for link <- Floki.find(document, "[data-role=settings_section_link]") do
        {:link, link |> Floki.text() |> String.trim(),
         link |> Floki.attribute("href") |> List.first()}
      end

    in_sections ++ direct
  end

  test "a member's sidebar links to the extension pages with settings of their own, and they open",
       %{account: account} do
    conn = conn(user: fake_user!(account), account: account)
    links = links(conn, "/settings")

    for {_section, _name, href} = link <- @member do
      assert link in links
      conn |> visit(href) |> wait_async() |> assert_has("[data-role=extension_settings]")
    end

    hrefs = for {_, _, href} <- links, do: href
    for {_, _, href} <- @instance, do: refute(href in hrefs)
  end

  test "an admin's instance sidebar links to the extension pages, and they open", %{
    account: account
  } do
    conn = conn(user: fake_admin!(account), account: account)
    links = links(conn, "/settings/instance")

    for {_section, _name, href} = link <- installed(@instance) do
      assert link in links
      conn |> visit(href) |> wait_async() |> assert_has("[data-role=extension_settings]")
    end
  end

  test "a moderator, who can't configure the instance, gets none of the instance links", %{
    account: account
  } do
    moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))

    hrefs =
      for {_, _, href} <- links(conn(user: moderator, account: account), "/settings/instance"),
          do: href

    assert hrefs != []
    for {_, _, href} <- @instance, do: refute(href in hrefs)
  end

  test "an extension that is off has no link", %{account: account} do
    # one that every flavour with these tests has
    Process.put([:bonfire_notify, :modularity], :disabled)

    links = links(conn(user: fake_admin!(account), account: account), "/settings/instance")

    refute Enum.any?(links, &match?({_, _, "/settings/instance/bonfire_notify"}, &1))

    assert {"Boundaries", "Default boundary", "/settings/instance/bonfire_ui_boundaries"} in links
  end
end
