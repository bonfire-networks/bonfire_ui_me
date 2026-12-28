defmodule Bonfire.UI.Me.AccountSettingsButtonsTest do
  @moduledoc "The action buttons of the account settings page are readable: they don't take the theme's secondary colour, which is close to the page background."
  use Bonfire.UI.Me.ConnCase, async: true
  @moduletag :ui

  import Ecto.Query, only: [from: 2]
  alias Bonfire.Data.Identity.Credential

  test "the password and email buttons of a passwordless account are readable" do
    account = fake_account!()
    # a magic-link account has no credential at all
    Bonfire.Common.Repo.delete_all(from(c in Credential, where: c.id == ^account.id))

    conn(user: fake_user!(account), account: account)
    |> visit("/settings/account")
    |> wait_async()
    # positive first: both buttons of the report are there
    |> assert_has("#account-sign-in [data-role=set_password] a.btn", text: "Set")
    |> assert_has("#account-sign-in a.btn", text: "Change")
    # "Set" alone doesn't say what gets set
    |> assert_has("#account-sign-in a.btn[aria-label='Set a password']")
    |> refute_has("#account-sign-in a.btn-secondary")
  end
end
