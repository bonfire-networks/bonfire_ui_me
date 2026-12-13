defmodule Bonfire.UI.Me.SettingsEnumLabelsTest do
  @moduledoc "Generated settings pages speak the reader's language: an enum's options show translated labels, never their stored values, and a row's name doesn't repeat the page it is on. See `team-docs/plans/settings-bug-batch-2.md` (E1, E2)."
  use Bonfire.UI.Me.ConnCase, async: true
  @moduletag :ui

  setup do
    account = fake_account!()
    {:ok, account: account}
  end

  describe "enum options (E1)" do
    test "the identity page labels header layout, corners and sign-in layout", %{
      account: account
    } do
      # "two_panels" is offered by the flavour that lists it (Jacobin's config)
      Process.put([:bonfire, :ui, :auth_layouts], ["minimal", "two_panels"])

      session =
        conn(user: fake_admin!(account), account: account)
        |> visit("/settings/instance/identity")

      for label <- ["Logo left", "Masthead", "Sharp", "Round", "Two panels"] do
        assert_has(session, "option", label, exact: true)
      end

      for raw <- ~w(logo_left masthead sharp round two_panels) do
        refute_has(session, "option", raw, exact: true)
      end
    end

    test "the appearance page labels accent and theme", %{account: account} do
      session =
        conn(user: fake_user!(account), account: account)
        |> visit("/settings/user/appearance")

      for label <- ["Blue", "Ember"] do
        assert_has(session, "option", label, exact: true)
      end

      # the theme row is the picker (`Bonfire.UI.Common.ChangeThemesLive`), which sets the mode with buttons
      assert_has(session, "button", "Use dark")

      for raw <- ~w(blue ember system light dark custom) do
        refute_has(session, "option", raw, exact: true)
      end
    end
  end

  # the row names are matched whole, as PhoenixTest's `text:` takes no pattern
  describe "row names (E2)" do
    test "no row on the appearance page is named after the page", %{account: account} do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings/user/appearance")
      |> assert_has("[data-role=generated_settings] form")
      |> refute_has("[data-role=generated_settings] form div", "Appearance", exact: true)
    end

    test "no row on the discussions page repeats the page's name", %{account: account} do
      session =
        conn(user: fake_user!(account), account: account)
        |> visit("/settings/user/discussions")
        |> assert_has("[data-role=generated_settings] form")

      for name <- ["Discussions default layout", "Discussions default sort"] do
        refute_has(session, "[data-role=generated_settings] form div", name, exact: true)
      end
    end
  end
end
