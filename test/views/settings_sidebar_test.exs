defmodule Bonfire.UI.Me.SettingsSidebarTest do
  @moduledoc "The settings sidebars are lists a screen reader can count: each collapsible group's links sit in their own list, never straight inside `<details>`. See `team-docs/plans/settings-bug-batch-2.md` (R2.22)."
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
end
