defmodule Bonfire.UI.Me.InstanceSetupInviteTest do
  @moduledoc "The last page of setting up an instance (`/settings/instance/setup/invite`): the test email and the first invite link."
  use Bonfire.UI.Me.ConnCase, async: false

  import Swoosh.TestAssertions

  alias Bonfire.Invite.Links

  @page "/settings/instance/setup/invite"
  @handler "Bonfire.UI.Me.InstanceSetup"

  setup do
    # so what is sent comes back to this process
    Process.put([:bonfire_mailer, Bonfire.Mailer, :mailer_behaviour], Bonfire.Mailer.Swoosh)
    account = fake_account!()

    # instance settings are mirrored into the global Application env, which the sandbox doesn't roll back
    on_exit(fn ->
      # only when a test saved it: there may be nothing under `:instance_setup` to delete it from
      if Bonfire.Common.Config.get([:ui, :instance_setup, :email_works]) != nil do
        [otp_app | keys] = Bonfire.Common.Config.keys_tree([:ui, :instance_setup, :email_works])
        Bonfire.Common.Config.delete(keys, otp_app)
      end
    end)

    {:ok, account: account, conn: conn(user: fake_admin!(account), account: account)}
  end

  # invite-only is never on in the test env, except through the settings that close open signups
  defp only_by_invite, do: Process.put([:bonfire, :env], :prod)

  defp open(conn) do
    {:ok, view, _html} = live(conn, @page)
    view
  end

  defp click(view, id), do: view |> element("#" <> id) |> render_click()

  # sending is done in the background
  defp send_test_email(view, params \\ %{}) do
    render_hook(view, @handler <> ":send_test_email", params)
    render_async(view)
  end

  defp member_view do
    account = fake_account!()
    {:ok, view, _html} = live(conn(user: fake_user!(account), account: account), "/settings")
    view
  end

  defp email_step_done? do
    step = Enum.find(Bonfire.UI.Me.InstanceSetupStepsLive.steps(), &(&1.key == :email))
    step.done?.(nil)
  end

  defp invites, do: repo().all(Bonfire.InviteLink)

  test "a member can't open it" do
    account = fake_account!()

    assert conn(user: fake_user!(account), account: account) |> get(@page) |> redirected_to()
  end

  test "the invite link comes before the test email", %{conn: conn} do
    only_by_invite()

    assert has_element?(open(conn), "section:has(#instance_setup_make_invite) + [data-role=test_email]")
  end

  describe "the test email" do
    test "goes to the admin's own address, whatever the event says", %{conn: conn, account: account} do
      address = account.email.email_address
      view = open(conn)

      send_test_email(view, %{
        "address" => "someone@else.example",
        "email" => "someone@else.example"
      })

      assert_email_sent(fn email -> assert email.to == [{"", address}] end)
      refute_email_sent()
      assert has_element?(view, "[data-role=test_email][data-state=sent]", address)
    end

    test "says email works once it arrived", %{conn: conn} do
      view = open(conn)
      send_test_email(view)
      click(view, "instance_setup_email_arrived")

      assert has_element?(view, "[data-role=test_email][data-state=arrived]", "Email works")
      # the pressed button is gone, so what took its place takes the focus
      assert has_element?(view, "#instance_setup_email_works[tabindex='-1'][phx-mounted*=focus]")
      refute has_element?(view, "#instance_setup_send_test_email")
      # for the dashboard's steps
      assert email_step_done?()
    end

    test "says what to do when it didn't arrive, and can be sent again", %{conn: conn} do
      view = open(conn)
      send_test_email(view)
      click(view, "instance_setup_email_missing")
      assert has_element?(view, "[data-role=test_email][data-state=missing]", "spam")
      refute email_step_done?()

      send_test_email(view)
      assert has_element?(view, "[data-role=test_email][data-state=sent]")
    end

    test "says so when the mail service refuses it", %{conn: conn} do
      Repatch.patch(Bonfire.Mailer, :send_now, [mode: :shared], fn _, _ -> {:error, :mailer} end)
      view = open(conn)
      Repatch.allow(self(), view.pid)

      send_test_email(view)

      assert has_element?(view, "[data-role=test_email][data-state=failed]", "couldn't be sent")
    end

    test "gives up on a mail server that doesn't answer, and shows it is sending meanwhile", %{conn: conn} do
      Process.put(Bonfire.Common.Config.keys_tree([:ui, :instance_setup, :test_email_timeout]), 200)
      Repatch.patch(Bonfire.Mailer, :send_now, [mode: :shared], fn _, _ -> Process.sleep(5_000) end)
      view = open(conn)
      Repatch.allow(self(), view.pid)

      click(view, "instance_setup_send_test_email")
      # not `disabled`, which would take the focus off it
      assert has_element?(view, "#instance_setup_send_test_email[aria-disabled=true]:not([disabled])")

      render_async(view, 2_000)
      assert has_element?(view, "[data-role=test_email][data-state=failed]", "couldn't be sent")
    end

    test "is still asked about when the page is opened again, as after a reconnect", %{conn: conn} do
      view = open(conn)
      send_test_email(view)
      path = assert_patch(view)

      {:ok, view, _html} = live(conn, path)
      assert has_element?(view, "[data-role=test_email][data-state=sent]")
      # nothing was pressed since, so the focus stays where it is
      refute has_element?(view, "[phx-mounted*=focus]")
    end

    test "can't be sent over and over", %{conn: conn} do
      Process.put([:bonfire, :rate_limit, :disabled], false)
      Process.put([:bonfire, :rate_limit, :instance_setup_test_email], limit: 1, scale_ms: 60_000)
      view = open(conn)

      send_test_email(view)
      assert_email_sent()

      send_test_email(view)
      refute_email_sent()
    end

    test "can't be sent by a member from another page" do
      render_hook(member_view(), @handler <> ":send_test_email", %{})

      refute_email_sent()
    end

    test "warns when no mail service is set up", %{conn: conn} do
      refute has_element?(open(conn), "[data-role=no_mail_service]")

      Process.put([:bonfire_mailer, Bonfire.Mailer.Swoosh, :adapter], Swoosh.Adapters.Mua)
      # before the invite link, as new people have to confirm their email address
      assert has_element?(open(conn), "[data-role=no_mail_service] + section:has(#instance_setup_share_heading)")

      # the instance's own SMTP server uses the same adapter
      Process.put([:bonfire_mailer, Bonfire.Mailer.Swoosh, :relay], "smtp.example.org")
      refute has_element?(open(conn), "[data-role=no_mail_service]")
    end
  end

  describe "sharing" do
    test "makes one link, which works for 28 days", %{conn: conn} do
      only_by_invite()
      view = open(conn)
      assert invites() == []

      click(view, "instance_setup_make_invite")
      # only copying the address is worth remembering, as a link can be looked up
      refute has_element?(view, "#instance_setup_copy[phx-click]")

      assert [invite] = invites()
      assert invite.max_days_valid == 28
      assert is_nil(invite.max_uses)
      assert Links.redeemable?(invite)

      url = Bonfire.Common.URIs.base_url() <> "/signup/invitation/" <> invite.id
      assert has_element?(view, "#instance_setup_share_url", url)
      assert has_element?(view, "#instance_setup_copy[data-clipboard-text='#{url}']")
      assert has_element?(view, "[data-role=invite_works_until]")
      refute has_element?(view, "#instance_setup_make_invite")
      # the pressed button is gone, so the one in its place takes the focus
      assert has_element?(view, "#instance_setup_copy[phx-mounted*=focus]")
    end

    test "keeps the link when the page is opened again, but not one that no longer works", %{conn: conn} do
      only_by_invite()
      view = open(conn)
      click(view, "instance_setup_make_invite")
      path = assert_patch(view)
      [invite] = invites()

      {:ok, view, _html} = live(conn, path)
      assert has_element?(view, "#instance_setup_share_url", invite.id)

      {:ok, _} = Links.delete(invite, skip_boundary_check: true)
      {:ok, view, _html} = live(conn, path)
      assert has_element?(view, "#instance_setup_make_invite")
    end

    test "says nobody can join when invites are needed but turned off", %{conn: conn} do
      only_by_invite()
      Process.put([:bonfire_invite_links, Links, :modularity], :disabled)
      {:ok, _view, html} = live(conn, @page)

      assert html =~ "Nobody can join yet"
      refute html =~ "instance_setup_share_url"
      refute html =~ "instance_setup_make_invite"
    end

    test "a member can't make one from another page" do
      render_hook(member_view(), @handler <> ":make_invite", %{})

      assert invites() == []
    end

    test "a member can't say the address was copied from another page" do
      render_hook(member_view(), @handler <> ":address_copied", %{})

      assert Bonfire.Common.Config.get([:ui, :instance_setup, :address_copied]) == nil
    end

    test "offers the address where anyone can join", %{conn: conn} do
      view = open(conn)

      refute has_element?(view, "#instance_setup_make_invite")
      assert has_element?(view, "#instance_setup_share_url", Bonfire.Common.URIs.base_url())
      # nothing was pressed, so opening the page doesn't move the focus
      refute has_element?(view, "[phx-mounted*=focus]")
    end
  end
end
