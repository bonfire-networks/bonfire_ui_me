defmodule Bonfire.UI.Me.SettingsFirstTreeTest do
  @moduledoc """
  The settings categories declared so far sit under two roots, "Look & feel" and "Content", which the settings sidebars show as headings over their pages.
  """
  use Bonfire.UI.Me.ConnCase, async: true
  @moduletag :ui

  alias Bonfire.Common.ConfigSettingsRegistry

  @look [:appearance, :interface, :identity]
  @content [:posting, :discussions]

  setup do
    account = fake_account!()
    {:ok, account: account}
  end

  defp pages_under(conn, path, heading) do
    document =
      visit(conn, path).view
      |> Phoenix.LiveViewTest.render()
      |> Floki.parse_document!()

    groups = Floki.find(document, "[data-role=settings_pages] > li > details")

    assert group =
             Enum.find(groups, &(Floki.text(Floki.find(&1, "summary")) =~ heading)),
           "no heading #{heading} in the sidebar"

    group |> Floki.attribute("a", "href") |> MapSet.new()
  end

  test "the registry has the roots and puts the five categories under them" do
    tree = ConfigSettingsRegistry.category_tree()

    assert [:look, :content] -- Map.keys(tree) == []
    assert tree[:look].parent == nil
    assert tree[:content].parent == nil
    assert ConfigSettingsRegistry.category(:look)[:name] == "Look & feel"
    assert ConfigSettingsRegistry.category(:content)[:name] == "Content"

    for slug <- @look, do: assert(tree[slug].parent == :look, "#{slug} under :look")
    for slug <- @content, do: assert(tree[slug].parent == :content, "#{slug} under :content")

    kinds = for %{kind: kind, keys: [slug]} <- ConfigSettingsRegistry.warnings(), do: {kind, slug}

    for slug <- [:look, :content] ++ @look ++ @content,
        do: refute({:unknown_parent, slug} in kinds)
  end

  test "a member's sidebar shows Appearance under Look & feel and Discussions under Content", %{
    account: account
  } do
    conn = conn(user: fake_user!(account), account: account)

    assert "/settings/user/appearance" in pages_under(conn, "/settings", "Look & feel")
    assert "/settings/user/discussions" in pages_under(conn, "/settings", "Content")
  end

  test "an admin's instance sidebar shows all five under the two headings", %{account: account} do
    conn = conn(user: fake_admin!(account), account: account)

    look = pages_under(conn, "/settings/instance", "Look & feel")
    content = pages_under(conn, "/settings/instance", "Content")

    for slug <- @look, do: assert("/settings/instance/#{slug}" in look)
    for slug <- @content, do: assert("/settings/instance/#{slug}" in content)
  end
end
