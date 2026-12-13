defmodule Bonfire.UI.Me.SettingsDeclaredDefaultsTest do
  @moduledoc """
  A generated settings page shows, for a setting nobody has set, the default the code uses where it reads it (`Settings.declare_and_get/4`'s default). See `team-docs/plans/settings-bugs-a3-a6.md` (A6).

  Both settings below have their default as their first option, so the page looks right even without it: only the `selected` option (or `checked` radio) tells them apart.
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

  # `ActivityLive` reads it with `:reply_to`. One of its labels is longer than a select shows, so the row has radios (`DeclaredSettingLive.enum_widget/1`)
  test "an enum of atoms nobody has set has its read site's default selected", %{conn: conn} do
    conn
    |> visit("/settings/user/discussions")
    |> assert_has("input[type=radio][value=reply_to]")
    |> assert_has("input[type=radio][checked][value=reply_to]")
  end

  # at instance scope the default goes to `Settings.__get__/3` rather than being shown as is (`settings_live_handler.ex:556-566`)
  test "an instance setting nobody has set has its read site's default selected" do
    account = fake_account!()

    conn(user: fake_admin!(account), account: account)
    |> visit("/settings/instance/discussions")
    |> assert_has("input[type=radio][value=reply_to]")
    |> assert_has("input[type=radio][checked][value=reply_to]")
  end

  # a regression guard, green before the fix: `runtime_config.ex` already configures `:nested`, so this pins that the generated row agrees with the Behaviours page's radios (A11, decided 9 December 2026, `team-docs/plans/settings-bug-batch-2.md`)
  test "the discussions layout nobody has set has nested threads selected", %{conn: conn} do
    select_id =
      [Bonfire.UI.Social.ThreadLive, :thread_mode]
      |> Bonfire.Common.Config.keys_tree()
      |> Bonfire.UI.Common.DeclaredSettingLive.dom_id()

    conn
    |> visit("/settings/user/discussions")
    |> assert_has("##{select_id} option[selected][value=nested]")
  end

  # signed-in members never see the guest Home, so its widget keys are the instance's only (E3, decided 9 December 2026, `team-docs/plans/settings-bug-batch-2.md`)
  test "the guest Home's widget keys may be set for the instance only" do
    for keys <- [
          [Bonfire.Web.Views.HomeLive, :include, :intro],
          [Bonfire.Web.Views.HomeLive, :area, :intro],
          [:ui, :widget_order, :home_main_widgets]
        ] do
      declaration =
        keys
        |> Bonfire.Common.Config.keys_tree()
        |> Bonfire.Common.ConfigSettingsRegistry.declaration()

      assert declaration[:scopes] == [:instance], "#{inspect(keys)}: #{inspect(declaration)}"
    end
  end
end
