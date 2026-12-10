defmodule Bonfire.UI.Me.SettingsSearchTest do
  @moduledoc "The settings search results page, `/settings/<scope>/search?q=` (`Bonfire.UI.Me.SettingsSearchLive`). See `team-docs/plans/settings-search-results-page.md`."
  use Bonfire.UI.Me.ConnCase, async: true
  @moduletag :ui

  doctest Bonfire.UI.Me.SettingsSearchLive, import: true

  setup do
    account = fake_account!()
    {:ok, account: account}
  end

  test "a user's search finds a declared setting, linked to its row", %{account: account} do
    anchor =
      Bonfire.UI.Common.DeclaredSettingLive.dom_id([:bonfire, :ui, :thread, :max_visual_depth])

    conn(user: fake_user!(account), account: account)
    |> visit("/settings/user/search?q=nest")
    |> assert_has("#settings_search_results", text: "Max nesting depth")
    |> assert_has("#settings_search_results a[href='/settings/user/discussions##{anchor}']")
  end

  test "a term nothing matches says so", %{account: account} do
    conn(user: fake_user!(account), account: account)
    |> visit("/settings/user/search?q=zzqxnothing")
    |> assert_has("#settings_search_empty", text: "No settings match")
    |> assert_has("#settings_search_empty a[href='/settings/user/config_settings_registry']")
    |> refute_has("#settings_search_results")
  end

  # `Corners` declares no `access:`, so only `:configure` may change it and nobody else may read it
  test "a moderator opens the instance search, without the settings they may not read", %{
    account: account
  } do
    moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))

    conn(user: moderator, account: account)
    |> visit("/settings/instance/search?q=corners")
    |> assert_path("/settings/instance/search")
    |> refute_has("#settings_search_results", text: "Corners")
    # the registry page needs `:configure`, so its link isn't offered
    |> refute_has("#settings_search_empty a")

    anchor = Bonfire.UI.Common.DeclaredSettingLive.dom_id([:bonfire, :ui, :theme, :guest_corners])

    conn(user: fake_admin!(account), account: account)
    |> visit("/settings/instance/search?q=corners")
    |> assert_has("#settings_search_results", text: "Corners")
    |> assert_has("#settings_search_results a[href='/settings/instance/identity##{anchor}']")
  end

  test "a plain user is refused the instance search", %{account: account} do
    conn(user: fake_user!(account), account: account)
    |> visit("/settings/instance/search?q=corners")
    |> assert_path("/error/unauthorized")
  end

  # account settings have no search (frame decision 1, `team-docs/plans/local plans/settings-search-results-page/frame.md`), so its URL must not open a titled page with nothing under it (A10, `team-docs/plans/settings-bug-batch-2.md`)
  # sent to the user's search with the same term (frame decision 5A)
  test "the account scope has no titled empty search page", %{account: account} do
    conn(user: fake_user!(account), account: account)
    |> visit("/settings/account/search?q=nest")
    |> assert_path("/settings/user/search", query_params: %{q: "nest"})
    |> assert_has("#settings_search_results", text: "Max nesting depth")
  end

  test "a search term that isn't text searches for nothing", %{account: account} do
    conn(user: fake_user!(account), account: account)
    |> visit("/settings/account/search?q[a]=b")
    |> assert_path("/settings/user/search", query_params: %{q: ""})
  end

  describe "a search term that is not text" do
    test "a search term that isn't text renders the user search, searching for nothing", %{
      account: account
    } do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings/user/search?q[a]=b")
      |> assert_path("/settings/user/search")
      |> assert_has("#settings_search_form")
      |> refute_has("#settings_search_empty")
      |> refute_has("#settings_search_results")
    end

    test "a search term that isn't text renders the instance search, searching for nothing", %{
      account: account
    } do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/search?q[a]=b")
      |> assert_path("/settings/instance/search")
      |> assert_has("#settings_search_form")
      |> refute_has("#settings_search_empty")
      |> refute_has("#settings_search_results")
    end
  end

  describe "search and browser history" do
    test "typing in the search replaces the URL rather than adding a history entry", %{
      account: account
    } do
      {:ok, view, _html} =
        live(conn(user: fake_user!(account), account: account), "/settings/user/search?q=n")

      view
      |> form("#settings_search_form", q: "ne")
      |> render_change()

      assert patch_kind(view, "/settings/user/search?q=ne") == :replace

      view
      |> form("#settings_search_form", q: "nes")
      |> render_change()

      assert patch_kind(view, "/settings/user/search?q=nes") == :replace
    end
  end

  # `assert_patch/2` drops the patch's `kind` (`:push` or `:replace`), which the test client receives with it (`Phoenix.LiveViewTest.ClientProxy.send_patch/3`), so this reads the same message itself
  defp patch_kind(%{proxy: {ref, topic, _pid}}, to) do
    assert_receive {^ref, {:patch, ^topic, %{to: ^to} = opts}}
    opts[:kind]
  end
end
