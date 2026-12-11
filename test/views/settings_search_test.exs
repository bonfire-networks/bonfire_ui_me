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

    # links only, as the rows would show: the results are all on one page
    me =
      current_user(
        Bonfire.Common.Settings.put([Bonfire.UI.Me.SettingsSearchLive, :show_forms], :never,
          current_user: fake_user!(account)
        )
      )

    conn(user: me, account: account)
    |> visit("/settings/user/search?q=nest")
    |> assert_has("#settings_search_results", text: "Max nesting depth")
    |> assert_has(
      "#settings_search_results a[href='/settings/user/discussions?highlight=#{anchor}#highlighted']"
    )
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

    # links only, as the rows would show: the results are all on one page
    admin =
      current_user(
        Bonfire.Common.Settings.put([Bonfire.UI.Me.SettingsSearchLive, :show_forms], :never,
          current_user: fake_admin!(account)
        )
      )

    conn(user: admin, account: account)
    |> visit("/settings/instance/search?q=corners")
    |> assert_has("#settings_search_results", text: "Corners")
    |> assert_has(
      "#settings_search_results a[href='/settings/instance/identity?highlight=#{anchor}#highlighted']"
    )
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
      |> assert_has("#sidebar_settings_search_user")
      |> refute_has("#settings_search_empty")
      |> refute_has("#settings_search_results")
    end

    test "a search term that isn't text renders the instance search, searching for nothing", %{
      account: account
    } do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/search?q[a]=b")
      |> assert_path("/settings/instance/search")
      |> assert_has("#sidebar_settings_search_instance")
      |> refute_has("#settings_search_empty")
      |> refute_has("#settings_search_results")
    end
  end

  test "the category results come before the rows of the settings found", %{account: account} do
    me =
      current_user(
        Bonfire.Common.Settings.put([Bonfire.UI.Me.SettingsSearchLive, :show_forms], :always,
          current_user: fake_user!(account)
        )
      )

    {:ok, view, _html} =
      live(conn(user: me, account: account), "/settings/user/search?q=discussions")

    html = render(view)

    assert [category_at | _] = positions(html, "data-kind=\"category\"")
    assert [group_at | _] = positions(html, "data-role=\"settings_search_group\"")
    assert category_at < group_at
  end

  describe "when one page holds every result" do
    # a result's nav page: the second category of its path, or the first when it has one
    defp pages(term) do
      term
      |> Bonfire.Common.ConfigSettingsRegistry.search(:user, skip_boundary_check: true)
      |> Enum.map(fn result ->
        case result[:category_path] do
          [{root, _}] -> root
          [_, {page, _} | _] -> page
          _ -> nil
        end
      end)
      |> Enum.uniq()
    end

    setup do
      one_page = Enum.find(~w(threaded nest sorted), &match?([page] when page != nil, pages(&1)))
      two_pages = Enum.find(~w(a e s), &(length(pages(&1)) > 1))
      {:ok, one_page: one_page, two_pages: two_pages}
    end

    test "a term found on one page shows its rows without a click, and no way to show all", %{
      account: account,
      one_page: term
    } do
      assert term, "no probe term has all its results on one page"

      [result | _] =
        Bonfire.Common.ConfigSettingsRegistry.search(term, :user, skip_boundary_check: true)

      row = "form[data-scope='#{Bonfire.UI.Common.DeclaredSettingLive.dom_id(result.keys)}']"

      conn(user: fake_user!(account), account: account)
      |> visit("/settings/user/search?q=#{term}")
      |> assert_has(row)
      |> refute_has("[data-role=settings_search_show_all]")
    end

    test "a term found on two pages shows links only", %{account: account, two_pages: term} do
      assert term, "no probe term has results on two pages"

      conn(user: fake_user!(account), account: account)
      |> visit("/settings/user/search?q=#{term}")
      |> assert_has("#settings_search_links a")
      |> refute_has("[data-role=settings_search_group]")
    end

    test "with the rows set to links only, the one-page term still shows links only", %{
      account: account,
      one_page: term
    } do
      assert term, "no probe term has all its results on one page"

      me =
        current_user(
          Bonfire.Common.Settings.put([Bonfire.UI.Me.SettingsSearchLive, :show_forms], :never,
            current_user: fake_user!(account)
          )
        )

      conn(user: me, account: account)
      |> visit("/settings/user/search?q=#{term}")
      |> assert_has("#settings_search_links a")
      |> refute_has("[data-role=settings_search_group]")
    end
  end

  defp positions(html, needle) do
    html |> :binary.matches(needle) |> Enum.map(&elem(&1, 0))
  end

  describe "search and browser history" do
    test "typing in the search replaces the URL rather than adding a history entry", %{
      account: account
    } do
      {:ok, view, _html} =
        live(conn(user: fake_user!(account), account: account), "/settings/user/search?q=n")

      view
      |> form("#sidebar_settings_search_user", q: "ne")
      |> render_change()

      assert patch_kind(view, "/settings/user/search?q=ne") == :replace

      view
      |> form("#sidebar_settings_search_user", q: "nes")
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
