defmodule Bonfire.UI.Me.ChangePasswordController.Test do
  use Bonfire.UI.Me.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"

  import Ecto.Query
  alias Bonfire.Me.Accounts
  alias Bonfire.Data.Identity.Account
  alias Bonfire.Data.Identity.Credential

  @new_password "a-brand-new-password"

  # A passwordless / magic-link account has no credential row at all (password_hash is NOT NULL),
  # so simulate one by removing the credential a normal fixture creates. Reload from the DB afterwards
  # so the in-memory struct reflects the now-missing credential (Repo.preload won't refetch a loaded assoc).
  defp remove_password!(account) do
    repo().delete_all(from(c in Credential, where: c.id == ^account.id))
    repo().get!(Account, account.id)
  end

  defp fresh(id), do: repo().get!(Account, id)

  defp change_password_params(extra \\ %{}) do
    %{
      "change_password_fields" =>
        Map.merge(
          %{"password" => @new_password, "password_confirmation" => @new_password},
          extra
        )
    }
  end

  test "a passwordless account can set a password without providing a current one" do
    account = fake_account!() |> remove_password!()
    # precondition: the fixture really is passwordless (else the test wouldn't exercise the path)
    refute Accounts.account_has_password?(account)

    conn = conn(account: account)
    conn = post(conn, "/account/password/change", change_password_params())

    # success redirects home
    assert conn.status in [301, 302, 303]
    # and the account now has a password...
    assert Accounts.account_has_password?(fresh(account.id))
    # ...that is actually the one we set (i.e. it can be used to log in) — the real proof
    assert Accounts.login_valid?(account.id, @new_password)
    refute Accounts.login_valid?(account.id, "not-the-password")
    refute get_session(conn, :resetting_password)
  end

  test "an account with a password still requires the current password" do
    account = fake_account!()
    # precondition
    assert Accounts.account_has_password?(account)

    conn = conn(account: account)
    # no old_password supplied
    conn = post(conn, "/account/password/change", change_password_params())

    # must NOT succeed: the page is re-rendered with an error rather than redirecting home
    refute conn.status in [301, 302, 303]
    assert Accounts.account_has_password?(fresh(account.id))
  end

  test "just signing in by email link lets an account with a password set a new one without the old" do
    # e.g. a Ghost member whose account came with a random password nobody knows, on a passwordless instance where "forgot password" sends a sign-in link rather than a reset
    account = fake_account!()
    assert Accounts.account_has_password?(account)

    conn =
      conn(account: account)
      |> put_session(:sudo_proof, %{email: System.system_time(:millisecond)})
      |> post("/account/password/change", change_password_params())

    assert conn.status in [301, 302, 303]
    assert Accounts.login_valid?(account.id, @new_password)
  end

  test "an email sign-in that is no longer fresh still requires the current password" do
    account = fake_account!()
    an_hour_ago = System.system_time(:millisecond) - to_timeout(hour: 1)

    conn =
      conn(account: account)
      |> put_session(:sudo_proof, %{email: an_hour_ago})
      |> post("/account/password/change", change_password_params())

    refute conn.status in [301, 302, 303]
    refute Accounts.login_valid?(account.id, @new_password)
  end

  test "when the account's other sessions cannot be ended, this session is left as it was" do
    # an account that was never stored: its settings cannot be written, so the revoke really fails
    gone = %{id: Needle.ULID.generate()}

    conn = init_test_session(build_conn(), %{})
    conn = Bonfire.UI.Me.Sudo.revoke_other_sessions(conn, gone)

    refute get_session(conn, :session_started_at)
  end

  test "changing the password signs out other browsers, and this one stays signed in" do
    account = fake_account!()
    me = fake_user!(account)
    other_browser = conn(user: me, account: account)
    assert html_response(get(other_browser, "/settings/user/profile"), 200)

    conn =
      conn(user: me, account: account)
      |> put_session(:resetting_password, true)
      |> post("/account/password/change", change_password_params())

    assert conn.status in [301, 302, 303]

    assert html_response(get(conn, "/settings/user/profile"), 200)
    assert redirected_to(get(other_browser, "/settings/user/profile")) =~ "/login"
  end

  test "changing the password disconnects the account's open pages, only once this browser was sent its new session" do
    account = fake_account!()
    me = fake_user!(account)
    alt = fake_user!(account)
    topics = ["socket_account:#{account.id}", "socket_user:#{me.id}", "socket_user:#{alt.id}"]
    Enum.each(topics, &Bonfire.Web.Endpoint.subscribe/1)

    conn(user: me, account: account)
    |> put_session(:resetting_password, true)
    |> post("/account/password/change", change_password_params())

    # this browser's other tabs reconnect as soon as they are disconnected, and would be signed out if that came before the new cookie
    {:messages, messages} = Process.info(self(), :messages)
    sent_at = Enum.find_index(messages, &(&1 == {:plug_conn, :sent}))
    assert is_integer(sent_at)

    for topic <- topics do
      disconnected_at =
        Enum.find_index(
          messages,
          &match?(%Phoenix.Socket.Broadcast{event: "disconnect", topic: ^topic}, &1)
        )

      assert is_integer(disconnected_at), "nothing disconnected #{topic}"
      assert disconnected_at > sent_at
    end
  end

  test "a password that wasn't changed disconnects nothing" do
    account = fake_account!()
    me = fake_user!(account)
    Bonfire.Web.Endpoint.subscribe("socket_user:#{me.id}")

    # no old password given
    conn(user: me, account: account)
    |> post("/account/password/change", change_password_params())

    refute_received %Phoenix.Socket.Broadcast{event: "disconnect"}
  end

  test "a successful reset consumes the one-time resetting-password session flag" do
    account = fake_account!()

    conn =
      conn(account: account)
      |> put_session(:resetting_password, true)
      |> post("/account/password/change", change_password_params())

    assert conn.status in [301, 302, 303]
    refute get_session(conn, :resetting_password)
    assert Accounts.login_valid?(account.id, @new_password)
  end
end
