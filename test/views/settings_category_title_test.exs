defmodule Bonfire.UI.Me.SettingsCategoryTitleTest do
  @moduledoc """
  A generated settings page is titled with its category's declared `name:`, translated.

  The fixture language is Italian (`it` is one of the test locales): `:discussions` is declared as `l("Discussions")` in `bonfire_ui_social`, which `it` translates as "Discussioni". In English every declared name is also its capitalised slug, so only a translation tells the two apart.
  """
  use Bonfire.UI.Me.ConnCase, async: false

  alias Bonfire.Common.Settings

  defp in_italian(user) do
    {:ok, %{__context__: %{current_user: user}}} =
      Settings.put([Bonfire.Common.Localise.Cldr, :default_locale], "it", current_user: user)

    user
  end

  test "a member's generated settings page is titled with the category's translated name" do
    account = fake_account!()
    me = in_italian(fake_user!(account))

    conn(user: me, account: account)
    |> visit("/settings/user/discussions")
    |> assert_has("[data-role=page_title]", text: "Discussioni")
  end

  test "an instance's generated settings page is titled with the category's translated name" do
    account = fake_account!()
    admin = in_italian(fake_admin!(account))

    conn(user: admin, account: account)
    |> visit("/settings/instance/discussions")
    |> assert_has("[data-role=page_title]", text: "Discussioni")
  end

  # its address is a link page's, so it has the name the sidebar gives it, not its slug ("Blocks_import")
  test "a hand-written settings page is titled with the name of its link" do
    account = fake_account!()

    for {user, path, title} <- [
          {fake_user!(account), "/settings/user/blocks_import", "Import block lists"},
          {fake_user!(account), "/settings/user/bonfire_ui_boundaries", "Default boundary"},
          {fake_admin!(account), "/settings/instance/boundaries/acls", "Boundary presets"},
          {fake_admin!(account), "/settings/instance/bonfire_federate_activitypub",
           "Federation settings"}
        ] do
      conn(user: user, account: account)
      |> visit(path)
      |> assert_has("[data-role=page_title]", text: title)
    end
  end

  # `about` has its own page but no link and no declared category, so nothing gives it a `name:`
  test "a settings page that is neither linked nor a declared category is titled with its capitalised slug" do
    account = fake_account!()

    conn(user: fake_admin!(account), account: account)
    |> visit("/settings/instance/about")
    |> assert_has("[data-role=page_title]", text: "About")
  end
end
