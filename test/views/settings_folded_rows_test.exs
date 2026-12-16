defmodule Bonfire.UI.Me.SettingsFoldedRowsTest do
  @moduledoc "A folded settings row or sidebar section stays as the person left it when another setting is saved. That happens in the browser, in the `PersistDetails` hook, so this only checks that none of them is missing it."
  use Bonfire.UI.Me.ConnCase, async: true

  setup do
    account = fake_account!()
    {:ok, conn: conn(user: fake_admin!(account), account: account)}
  end

  for path <- [
        "/settings/user/profile",
        "/settings/user/import",
        "/settings/user/export",
        "/settings/account",
        "/settings/instance/terms"
      ] do
    test "every folded row and section of #{path} keeps its state", %{conn: conn} do
      conn
      |> visit(unquote(path))
      |> wait_async()
      |> assert_has("details[class~='group/drill']")
      |> refute_has("details[class~='group/drill']:not([phx-hook])")
      |> refute_has("details[data-role=settings_nav_section]:not([phx-hook])")
    end
  end
end
