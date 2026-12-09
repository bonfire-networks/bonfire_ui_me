defmodule Bonfire.UI.Me.SettingsHeaderAsideTest do
  @moduledoc "Each settings tab sets or clears the header's scope switcher, so a live patch from a tab that has one doesn't leave it on a tab that doesn't; and the switcher's links have no trailing `/`. See `team-docs/plans/settings-bug-batch-1.md` (A4, R2.23)."
  use Bonfire.UI.Me.ConnCase, async: false
  @moduletag :ui

  @switcher "[id^='preferences_scope_dropdown_']"

  describe "instance settings" do
    setup do
      account = fake_account!()
      {:ok, conn: conn(user: fake_admin!(account), account: account)}
    end

    for tab <- ["members", "remote_users", "remote_instances", "federation_status", "search"] do
      test "patching from preferences to #{tab} drops the scope switcher", %{conn: conn} do
        {:ok, view, html} = live(conn, "/settings/instance/preferences")
        # control: preferences has one
        assert html =~ "preferences_scope_dropdown_"

        refute render_patch(view, "/settings/instance/#{unquote(tab)}") =~
                 "preferences_scope_dropdown_"
      end
    end

    # the bare page sets no tab of its own (`handle_params/3` catch-all)
    test "patching from preferences to the bare instance settings page drops the scope switcher",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, "/settings/instance/preferences")

      refute render_patch(view, "/settings/instance") =~ "preferences_scope_dropdown_"
    end
  end

  describe "user settings" do
    setup do
      account = fake_account!()
      {:ok, conn: conn(user: fake_user!(account), account: account)}
    end

    for tab <- ["profile", "search"] do
      test "patching from preferences to #{tab} drops the scope switcher", %{conn: conn} do
        {:ok, view, html} = live(conn, "/settings/user/preferences")
        assert html =~ "preferences_scope_dropdown_"

        refute render_patch(view, "/settings/user/#{unquote(tab)}") =~
                 "preferences_scope_dropdown_"
      end
    end

    # a tab with an id goes through the `%{"tab" => _, "id" => _}` clause, ahead of the per-tab ones
    test "patching from preferences to a tab with an id drops the scope switcher", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/settings/user/preferences")

      refute render_patch(view, "/settings/user/profile/details") =~ "preferences_scope_dropdown_"
    end

    test "the switcher's links don't end in a slash", %{conn: conn} do
      conn
      |> visit("/settings/user/preferences")
      |> assert_has("#{@switcher} a[href='/settings/account/preferences']")
      |> refute_has("#{@switcher} a[href$='/']")
    end
  end
end
