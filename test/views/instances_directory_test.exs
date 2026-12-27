defmodule Bonfire.UI.Me.InstancesDirectoryTest do
  use Bonfire.UI.Me.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"
  use Bonfire.Common.Config
  alias Bonfire.Federate.ActivityPub.Instances

  describe "guest pagination on the fediverse instances directory (without JavaScript)" do
    setup do
      # The instances directory reuses the users directory `show_to` setting
      # for this test process (and the LiveViews it starts) only, so async tests running alongside keep the global value
      Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :guests)

      limit = Bonfire.Common.Config.get(:default_pagination_limit, 2)

      # More than one page worth of known instances. Listing is `desc(:id)`,
      # so the last-created instance is newest (shown on the first page).
      total = limit * 2 + 1

      for n <- 1..total do
        {:ok, _peer} = Instances.get_or_create("https://dir-instance-#{n}.test/actor")
      end

      %{limit: limit, total: total}
    end

    test "clicking 'Next page' as a guest shows the next instances, not a blank page", %{
      total: total,
      limit: limit
    } do
      # a guest has no LiveView socket, so the page they get is the static render, which `visit` does not give (it connects a LiveView)
      # conn()
      # |> visit("/known_instances")
      # # The first page lists the newest known instances
      # |> assert_has("a", text: "dir-instance-#{total}.test")
      # # The no-JS guest fallback link must be present (this is the bug: it isn't)
      # |> assert_has("a[data-id=next_page]", text: "Next page")
      # # Following it must show the NEXT instances, not a blank page nor the same ones
      # |> click_link("a[data-id=next_page]", "Next page")
      # |> refute_has("a", text: "dir-instance-#{total}.test")
      # |> assert_has("a", text: "dir-instance-#{total - limit}.test")

      first_page =
        conn()
        |> get_conn_render("/known_instances")
        # The first page lists the newest known instances
        |> assert_has("a", text: "dir-instance-#{total}.test")
        # The no-JS guest fallback link is on the static render
        |> assert_has("a[data-id=next_page]", text: "Next page")

      # Following it must show the NEXT instances, not a blank page nor the same ones
      conn()
      |> get_conn_render(static_href(first_page, "a[data-id=next_page]"))
      |> refute_has("a", text: "dir-instance-#{total}.test")
      |> assert_has("a", text: "dir-instance-#{total - limit}.test")
    end
  end

  # "Who can see the list of local users?" also gates the instances list
  describe "who can see the instances directory" do
    setup do
      account = fake_account!()
      member = fake_user!(account)
      admin_account = fake_account!()
      admin = fake_admin!(admin_account)
      # made last so it is the newest, on the first page
      {:ok, _peer} = Instances.get_or_create("https://dir-access-instance.test/actor")

      %{account: account, member: member, admin_account: admin_account, admin: admin}
    end

    # unset means admins only; `false` stands for it, as a `nil` in the process dictionary falls back to the default `:users`
    test "with no value set, a signed-in member is refused the instances directory", %{
      account: account,
      member: member
    } do
      show_directory_to(false)

      conn(user: member, account: account)
      |> visit("/known_instances")
      |> refute_has("a", text: "dir-access-instance.test")
    end

    test "with no value set, an admin sees the instances directory", %{
      admin_account: admin_account,
      admin: admin
    } do
      show_directory_to(false)

      conn(user: admin, account: admin_account)
      |> visit("/known_instances")
      |> assert_has("a", text: "dir-access-instance.test")
    end

    test "with :admins, a signed-in member is refused the instances directory", %{
      account: account,
      member: member
    } do
      show_directory_to(:admins)

      conn(user: member, account: account)
      |> visit("/known_instances")
      |> refute_has("a", text: "dir-access-instance.test")
    end

    test "with :admins, an admin sees the instances directory", %{
      admin_account: admin_account,
      admin: admin
    } do
      show_directory_to(:admins)

      conn(user: admin, account: admin_account)
      |> visit("/known_instances")
      |> assert_has("a", text: "dir-access-instance.test")
    end

    test "with :users, a signed-in member sees the instances directory", %{
      account: account,
      member: member
    } do
      show_directory_to(:users)

      conn(user: member, account: account)
      |> visit("/known_instances")
      |> assert_has("a", text: "dir-access-instance.test")
    end

    test "with :users, a guest is refused the instances directory" do
      show_directory_to(:users)

      conn()
      |> get_conn_render("/known_instances")
      |> refute_has("a", text: "dir-access-instance.test")
    end

    test "with :guests, a guest and a signed-in member both see the instances directory", %{
      account: account,
      member: member
    } do
      show_directory_to(:guests)

      conn()
      |> get_conn_render("/known_instances")
      |> assert_has("a", text: "dir-access-instance.test")

      conn(user: member, account: account)
      |> visit("/known_instances")
      |> assert_has("a", text: "dir-access-instance.test")
    end
  end

  describe "when the instances directory is shown to nobody" do
    setup do
      account = fake_account!()
      member = fake_user!(account)
      admin_account = fake_account!()
      admin = fake_admin!(admin_account)
      {:ok, _peer} = Instances.get_or_create("https://dir-access-instance.test/actor")
      show_directory_to(:nobody)

      %{account: account, member: member, admin_account: admin_account, admin: admin}
    end

    test "a guest is refused the instances directory" do
      conn()
      |> get_conn_render("/known_instances")
      |> refute_has("a", text: "dir-access-instance.test")
    end

    test "a signed-in member is refused the instances directory", %{
      account: account,
      member: member
    } do
      conn(user: member, account: account)
      |> visit("/known_instances")
      |> refute_has("a", text: "dir-access-instance.test")
    end

    test "an admin is refused the instances directory", %{
      admin_account: admin_account,
      admin: admin
    } do
      conn(user: admin, account: admin_account)
      |> visit("/known_instances")
      |> refute_has("a", text: "dir-access-instance.test")
    end
  end

  # the instances directory reads the users directory's `show_to`; set for this test process and its LiveViews only
  defp show_directory_to(value),
    do: Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], value)
end
