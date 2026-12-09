defmodule Bonfire.UI.Me.InstanceSettingsAdminChecksTest do
  @moduledoc "The scope switcher and an extension's instance settings page answer who may see the instance as the settings pages do (`Bonfire.UI.Me.InstanceSettings`, asked with `ensure_admin_check`), not with a bare `can?(:configure, :instance)`. See `team-docs/plans/settings-bug-batch-1.md` (R2.6)."
  use Bonfire.UI.Me.ConnCase, async: false
  @moduletag :ui

  @switcher_instance_link "[id^='preferences_scope_dropdown_'] a[href^='/settings/instance/']"

  test "an admin sees Instance in the scope switcher", %{} do
    account = fake_account!()
    admin = fake_admin!(account)

    conn(user: admin, account: account)
    |> visit("/settings/instance/preferences")
    |> assert_has(@switcher_instance_link, text: "Instance")
  end

  test "an admin opens an extension's instance settings", %{} do
    account = fake_account!()
    admin = fake_admin!(account)

    conn(user: admin, account: account)
    |> visit("/settings/instance/bonfire_ui_social")
    |> assert_path("/settings/instance/bonfire_ui_social")
    # the extension's header, rendered only past `ExtensionSettingsLive`'s own check, which raises otherwise
    |> assert_has("[data-tip='Extension info & source code']")
  end

  # `configuration` declares `read: :edit`, so this role opens it read-only
  test "a role that may look at an instance tab sees Instance in the switcher on that tab", %{} do
    account = fake_account!()
    editor = Bonfire.Me.Fake.instance_role!(fake_user!(account), :edit)

    conn(user: editor, account: account)
    |> visit("/settings/instance/configuration")
    |> assert_path("/settings/instance/configuration")
    |> assert_has(@switcher_instance_link, text: "Instance")
  end

  # control for the two above: the row follows the tab's access, so it isn't shown to everyone
  test "a plain user doesn't see Instance in the switcher" do
    account = fake_account!()

    conn(user: fake_user!(account), account: account)
    |> visit("/settings/user/preferences")
    |> assert_has("[id^='preferences_scope_dropdown_']")
    |> refute_has(@switcher_instance_link)
  end
end
