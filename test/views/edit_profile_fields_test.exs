defmodule Bonfire.UI.Me.EditProfileFieldsTest do
  @moduledoc "Each text of the profile saves on its own in the profile settings, leaving the others as they were."
  use Bonfire.UI.Me.ConnCase, async: true

  setup do
    account = fake_account!()
    me = fake_user!(account)

    {:ok, conn: conn(user: me, account: account), me: me}
  end

  defp profile(me),
    do: repo().preload(repo().get!(Bonfire.Data.Identity.User, me.id), :profile).profile

  test "saving the bio keeps the name, and stays on the page showing it", %{conn: conn, me: me} do
    name = profile(me).name

    conn
    |> visit("/settings/user/profile")
    |> wait_async()
    |> fill_in("Bio", with: "I read everything")
    |> within("#profile_summary_form", &click_button(&1, "Save"))
    |> assert_path("/settings/user/profile")
    |> assert_has("#profile_summary_drill summary", text: "I read everything")
    |> assert_has("#profile_name_drill summary", text: name)

    assert %{name: ^name, summary: summary} = profile(me)
    assert summary =~ "I read everything"
  end

  test "a name that is too short is refused, and the old one stays", %{conn: conn, me: me} do
    name = profile(me).name

    conn
    |> visit("/settings/user/profile")
    |> wait_async()
    |> fill_in("Full name", with: "x")
    |> within("#profile_name_form", &click_button(&1, "Save"))
    |> assert_has("[role=alert]")

    assert %{name: ^name} = profile(me)
  end
end
