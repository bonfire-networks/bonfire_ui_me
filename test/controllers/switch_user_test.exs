defmodule Bonfire.UI.Me.SwitchUserController.Test do
  use Bonfire.UI.Me.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"

  describe "index" do
    test "not logged in" do
      conn = conn()
      conn = get(conn, "/switch-user")
      assert redirected_to(conn) =~ "/login"
    end

    test "no users" do
      account = fake_account!()
      conn = conn(account: account)
      conn = get(conn, "/switch-user")
      assert redirected_to(conn) == "/create-user"
    end

    test "shows account's users" do
      account = fake_account!()
      alice = fake_user!(account)
      bob = fake_user!(account)
      conn = conn(account: account)
      conn = get(conn, "/switch-user")
      doc = floki_response(conn)
      user_previews = Floki.find(doc, ".component_user_preview")
      assert length(user_previews) == 2
      all_text = user_previews |> Enum.map(&Floki.text/1) |> Enum.join(" ")
      assert all_text =~ alice.profile.name
      assert all_text =~ bob.profile.name
    end
  end

  describe "index at max_per_account" do
    setup do
      Process.put([:bonfire_me, Bonfire.Me.Users, :max_per_account], 1)
      on_exit(fn -> Process.delete([:bonfire_me, Bonfire.Me.Users, :max_per_account]) end)
      account = fake_account!()
      {:ok, account: account, user: fake_user!(account)}
    end

    test "an admin sees the count and can still create profiles", %{account: account, user: user} do
      {:ok, _} = Bonfire.Me.Users.make_admin(user, skip_boundary_check: true)

      doc = get(conn(account: account), "/switch-user") |> floki_response()

      assert Floki.text(doc) =~ "1 of 1 profile"
      assert [_ | _] = Floki.find(doc, "a[href='/create-user']")
    end

    test "a signed-in moderator sees the count and can still create profiles", %{
      account: account,
      user: user
    } do
      Bonfire.Me.Fake.instance_moderator!(user)

      doc = get(conn(account: account, user: user), "/switch-user") |> floki_response()

      assert Floki.text(doc) =~ "1 of 1 profile"
      assert [_ | _] = Floki.find(doc, "a[href='/create-user']")
    end

    test "anyone else sees the count but no create tiles", %{account: account, user: user} do
      doc = get(conn(account: account, user: user), "/switch-user") |> floki_response()

      assert Floki.text(doc) =~ "1 of 1 profile"
      assert [] = Floki.find(doc, "a[href='/create-user']")
    end
  end

  describe "show" do
    test "not logged in" do
      conn = conn()
      conn = get(conn, "/switch-user/#{username()}")
      assert redirected_to(conn) =~ "/login"
    end

    test "not found" do
      account = fake_account!()
      _user = fake_user!(account)
      conn = conn(account: account)
      conn = get(conn, "/switch-user/#{username()}")
      assert redirected_to(conn) == "/switch-user"
    end

    test "not permitted" do
      alice = fake_account!()
      bob = fake_account!()
      _alice_user = fake_user!(alice)
      bob_user = fake_user!(bob)
      conn = conn(account: alice)
      conn = get(conn, "/switch-user/#{bob_user.character.username}")
      assert redirected_to(conn) == "/switch-user"
    end

    # what clicking a push notification for another profile opens (`notification_click.js`)
    test "by ID, going on to where the notification points" do
      account = fake_account!()
      alice = fake_user!(account)
      bob = fake_user!(account)
      go = "/discussion/#{Needle.ULID.generate()}/reply/1/#{Needle.ULID.generate()}"

      conn =
        conn(user: alice, account: account)
        |> get("/switch-user/#{bob.id}?go=#{URI.encode_www_form(go)}")

      assert redirected_to(conn) == go
      assert get_session(conn, :current_user_id) == bob.id
    end

    test "not permitted by ID either" do
      account = fake_account!()
      alice = fake_user!(account)
      someone_else = fake_user!(fake_account!())

      conn =
        conn(user: alice, account: account)
        |> get("/switch-user/#{someone_else.id}?go=/feed")

      assert redirected_to(conn) =~ "/switch-user"
      assert get_session(conn, :current_user_id) == alice.id
    end

    test "success" do
      account = fake_account!()

      user =
        fake_user!(account, %{name: "tester"})
        |> repo().preload([:character, :profile])

      conn = conn(account: account)
      conn = get(conn, "/switch-user/#{user.character.username}")
      next = redirected_to(conn)
      assert next == "/"
      conn = get(conn, "/dashboard")
      assert get_session(conn, :current_user_id) == user.id
      doc = floki_response(conn)
      assert [_] = Floki.find(doc, "[data-id='user_dashboard']")
    end

    # eg. a user whose profile row was lost: they are still listed in the switcher, so switching to them has to work too
    test "to a user that has no profile row" do
      account = fake_account!()
      user = fake_user!(account) |> repo().preload([:character])

      import Ecto.Query, only: [from: 2]
      repo().delete_all(from(p in Bonfire.Data.Social.Profile, where: p.id == ^user.id))

      conn = conn(account: account)
      conn = get(conn, "/switch-user/#{user.character.username}")
      assert redirected_to(conn) == "/"
      assert get_session(conn, :current_user_id) == user.id
    end

    # Logging straight into a profile records a per-profile last-seen (see `Accounts.login/2`), so reaching one by switching has to record it too. Otherwise a profile someone uses daily, but
    # always arrives at by switching, looks like it has never been used.
    test "records last-seen for the profile switched to" do
      account = fake_account!()
      user = fake_user!(account) |> repo().preload([:character])

      refute Bonfire.Social.Seen.last_date(account, user),
             "nothing should be recorded before the switch"

      conn = conn(account: account)
      conn = get(conn, "/switch-user/#{user.character.username}")
      assert redirected_to(conn) == "/"

      assert %DateTime{} = seen_at = Bonfire.Social.Seen.last_date(account, user)
      assert DateTime.to_date(seen_at) == Date.utc_today()
    end
  end
end
