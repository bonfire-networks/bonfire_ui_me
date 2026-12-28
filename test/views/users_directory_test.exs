defmodule Bonfire.UI.Me.UsersDirectoryTest do
  use Bonfire.UI.Me.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"
  use Bonfire.Common.Config
  alias Bonfire.Me.Fake
  @moduletag :ui

  # an instance's directory for a host we don't know (eg. a typo, or a scanner probing URLs) has no users to list
  describe "the directory of an instance that isn't known" do
    setup do
      Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :guests)
      :ok
    end

    test "says it's not found, by host or by id" do
      for instance <- ["unknown-host.example", Needle.UID.generate()] do
        assert_error_sent(404, fn -> get(conn(), "/users/instance/#{instance}") end)
      end
    end

    test "says it's not found for a made-up instance, without crashing the query" do
      for path <- [
            "/users/instance/%7Bsvg%7D",
            "/users/instance/mydigitalhouse.mine.nu/%7Bsvg%7D"
          ] do
        assert_error_sent(404, fn -> get(conn(), path) end)
      end
    end

    test "control: a known remote instance's directory lists its users" do
      Tesla.Mock.mock(fn env -> ActivityPub.Test.HttpRequestMock.request(env) end)
      {:ok, remote} = Bonfire.Federate.ActivityPub.Simulate.fake_remote_user()
      peer = Bonfire.Federate.ActivityPub.Instances.get_by_domain("mocked.local") |> from_ok()

      for instance <- [peer.display_hostname, peer.id] do
        assert html_response(get(conn(), "/users/instance/#{instance}"), 200) =~
                 e(remote, :character, :username, nil)
      end
    end

    test "control: a known instance's directory shows" do
      {:ok, peer} =
        Bonfire.Federate.ActivityPub.Instances.get_or_create(
          "https://known-host.example/users/someone"
        )

      for instance <- [peer.display_hostname, peer.id] do
        assert html_response(get(conn(), "/users/instance/#{instance}"), 200) =~
                 "known-host.example"
      end
    end
  end

  describe "guest pagination on the users directory (without JavaScript)" do
    setup do
      # Make the directory visible to guests
      # for this test process (and the LiveViews it starts) only, so async tests running alongside keep the global value
      Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :guests)

      limit = Bonfire.Common.Config.get(:default_pagination_limit, 2)

      # More than one page worth of users. The directory is reverse
      # chronological, so the highest-numbered user is newest (first page).
      total = limit * 2 + 1

      for n <- 1..total do
        Fake.fake_user!("directory user #{n}")
      end

      %{limit: limit, total: total}
    end

    test "clicking 'Next page' as a guest shows the next users, not a blank page", %{
      limit: limit,
      total: total
    } do
      # a guest has no LiveView socket, so the page they get is the static render, which `visit` does not give (it connects a LiveView)
      # conn()
      # |> visit("/users")
      # # The first page lists a page worth of users, newest first
      # |> assert_has("[data-id=profile_name]", count: limit)
      # |> assert_has("[data-id=profile_name]", text: "directory user #{total}")
      # # The no-JS guest fallback link must be present (this is the bug: it isn't)
      # |> assert_has("a[data-id=next_page]", text: "Next page")
      # # Following it must show the NEXT users, not a blank page nor the same ones
      # |> click_link("a[data-id=next_page]", "Next page")
      # |> assert_has("[data-id=profile_name]")
      # |> refute_has("[data-id=profile_name]", text: "directory user #{total}")
      # |> assert_has("[data-id=profile_name]", text: "directory user #{total - limit}")

      first_page =
        conn()
        |> get_conn_render("/users")
        # The first page lists a page worth of users, newest first
        |> assert_has("[data-id=profile_name]", count: limit)
        |> assert_has("[data-id=profile_name]", text: "directory user #{total}")
        # The no-JS guest fallback link is on the static render
        |> assert_has("a[data-id=next_page]", text: "Next page")

      # Following it must show the NEXT users, not a blank page nor the same ones
      conn()
      |> get_conn_render(static_href(first_page, "a[data-id=next_page]"))
      |> assert_has("[data-id=profile_name]")
      |> refute_has("[data-id=profile_name]", text: "directory user #{total}")
      |> assert_has("[data-id=profile_name]", text: "directory user #{total - limit}")
    end
  end

  describe "who can see the users directory" do
    setup do
      account = fake_account!()
      member = fake_user!(account)
      admin_account = fake_account!()
      admin = fake_admin!(admin_account)
      # made last so it is the newest, on the first page
      Fake.fake_user!("directory access listed user")

      %{account: account, member: member, admin_account: admin_account, admin: admin}
    end

    # unset means admins only; `false` stands for it, as a `nil` in the process dictionary falls back to the default `:users`
    test "with no value set, a signed-in member is refused the users directory", %{
      account: account,
      member: member
    } do
      show_directory_to(false)

      conn(user: member, account: account)
      |> visit("/users")
      |> refute_has("[data-id=profile_name]", text: "directory access listed user")
    end

    test "with no value set, an admin sees the users directory", %{
      admin_account: admin_account,
      admin: admin
    } do
      show_directory_to(false)

      conn(user: admin, account: admin_account)
      |> visit("/users")
      |> assert_has("[data-id=profile_name]", text: "directory access listed user")
    end

    test "with :admins, a signed-in member is refused the users directory", %{
      account: account,
      member: member
    } do
      show_directory_to(:admins)

      conn(user: member, account: account)
      |> visit("/users")
      |> refute_has("[data-id=profile_name]", text: "directory access listed user")
    end

    test "with :admins, an admin sees the users directory", %{
      admin_account: admin_account,
      admin: admin
    } do
      show_directory_to(:admins)

      conn(user: admin, account: admin_account)
      |> visit("/users")
      |> assert_has("[data-id=profile_name]", text: "directory access listed user")
    end

    test "with :users, a signed-in member sees the users directory", %{
      account: account,
      member: member
    } do
      show_directory_to(:users)

      conn(user: member, account: account)
      |> visit("/users")
      |> assert_has("[data-id=profile_name]", text: "directory access listed user")
    end

    test "with :users, a guest is refused the users directory" do
      show_directory_to(:users)

      conn()
      |> get_conn_render("/users")
      |> refute_has("[data-id=profile_name]", text: "directory access listed user")
    end

    test "with :guests, a guest and a signed-in member both see the users directory", %{
      account: account,
      member: member
    } do
      show_directory_to(:guests)

      conn()
      |> get_conn_render("/users")
      |> assert_has("[data-id=profile_name]", text: "directory access listed user")

      conn(user: member, account: account)
      |> visit("/users")
      |> assert_has("[data-id=profile_name]", text: "directory access listed user")
    end
  end

  describe "when the users directory is shown to nobody" do
    setup do
      account = fake_account!()
      member = fake_user!(account)
      admin_account = fake_account!()
      admin = fake_admin!(admin_account)
      Fake.fake_user!("directory access listed user")
      show_directory_to(:nobody)

      %{account: account, member: member, admin_account: admin_account, admin: admin}
    end

    test "a guest is refused the users directory" do
      conn()
      |> get_conn_render("/users")
      |> refute_has("[data-id=profile_name]", text: "directory access listed user")
    end

    test "a signed-in member is refused the users directory", %{
      account: account,
      member: member
    } do
      conn(user: member, account: account)
      |> visit("/users")
      |> refute_has("[data-id=profile_name]", text: "directory access listed user")
    end

    test "an admin is refused the users directory", %{
      admin_account: admin_account,
      admin: admin
    } do
      conn(user: admin, account: admin_account)
      |> visit("/users")
      |> refute_has("[data-id=profile_name]", text: "directory access listed user")
    end

    test "an admin can still pick who sees it in instance settings", %{
      admin_account: admin_account,
      admin: admin
    } do
      conn(user: admin, account: admin_account)
      |> visit("/settings/instance/registration")
      |> assert_has("input[name*=show_to][value=nobody], [name*=show_to] option[value=nobody]")
    end
  end

  # for this test process and its LiveViews only
  defp show_directory_to(value),
    do: Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], value)
end
