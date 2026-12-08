defmodule Bonfire.UI.Me.SettingsDeclaredDefaultsTest do
  @moduledoc """
  A generated settings page shows, for a setting nobody has set, the default the code uses where it reads it (`Settings.declare_and_get/4`'s default). See `team-docs/plans/settings-bugs-a3-a6.md` (A6).

  Both settings below have their default as their first option, so the page looks right even without it: only the `selected` option tells them apart.
  """
  use Bonfire.UI.Me.ConnCase, async: true
  @moduletag :ui

  setup do
    account = fake_account!()
    {:ok, conn: conn(user: fake_user!(account), account: account)}
  end

  # `ThreadBranchLive` reads it with `@default_max_visual_depth 3`, which the registry can't evaluate outside the module yet, so the row gets no default (frame decision 5, `team-docs/plans/settings-bugs-a3-a6.md`): the failing test for evaluating module attributes at the read site
  @tag :skip
  test "a setting nobody has set has its read site's default selected", %{conn: conn} do
    select_id =
      Bonfire.UI.Common.DeclaredSettingLive.dom_id([:bonfire, :ui, :thread, :max_visual_depth])

    conn
    |> visit("/settings/user/discussions")
    |> assert_has("##{select_id} option[value='3']")
    |> assert_has("##{select_id} option[selected][value='3']")
  end

  # `ActivityLive` reads it with `:reply_to`
  test "an enum of atoms nobody has set has its read site's default selected", %{conn: conn} do
    conn
    |> visit("/settings/user/discussions")
    |> assert_has("option[value=reply_to]")
    |> assert_has("option[selected][value=reply_to]")
  end

  # at instance scope the default goes to `Settings.__get__/3` rather than being shown as is (`settings_live_handler.ex:556-566`)
  test "an instance setting nobody has set has its read site's default selected" do
    account = fake_account!()

    conn(user: fake_admin!(account), account: account)
    |> visit("/settings/instance/discussions")
    |> assert_has("option[value=reply_to]")
    |> assert_has("option[selected][value=reply_to]")
  end
end
