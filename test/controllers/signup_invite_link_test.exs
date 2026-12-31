if Bonfire.Common.Extend.extension_enabled?(:bonfire_invite_links) and
     Bonfire.Common.Extend.extension_enabled?(:bonfire_classify) do
  defmodule Bonfire.UI.Me.SignupInviteLinkTest do
    @moduledoc "An invite link to a group or event, used by someone with no account: signing up with it lets them in once they have a profile, through the confirmation email and in another browser. Goes through the real pages."
    use Bonfire.UI.Me.ConnCase, async: false
    use Repatch.ExUnit

    alias Bonfire.Classify.Categories
    alias Bonfire.Classify.Simulate
    alias Bonfire.Invite.Links
    alias Bonfire.Me.Accounts

    setup do
      Bonfire.Me.Fake.clear_caches()
      Process.put(:federating, false)

      # with it unset, a signup with no invite counts as bypassing the confirmation
      System.put_env("INVITE_KEY_EMAIL_CONFIRMATION_BYPASS", "test_bypass_key")
      on_exit(fn -> System.delete_env("INVITE_KEY_EMAIL_CONFIRMATION_BYPASS") end)

      moderator = fake_user!()

      group =
        Simulate.fake_group!(moderator, %{
          name: "Garden circle",
          membership: "invite_only",
          visibility: "members:private",
          participation: "group_members",
          default_content_visibility: "members:private"
        })

      {:ok, moderator: moderator, group: group}
    end

    defp link!(maker, object, attrs \\ %{}) do
      assert {:ok, link} =
               Links.create(maker, Map.merge(%{"max_uses" => 5, "max_days_valid" => 2}, attrs),
                 object: object
               )

      link
    end

    defp uses_left(link) do
      assert {:ok, fresh} = Links.get(link.id)
      fresh.max_uses
    end

    defp flush_emails do
      receive do
        {:email, _} -> flush_emails()
      after
        0 -> :ok
      end
    end

    # what a visitor gets from the link: the page of the group or event
    defp open_as_visitor(link) do
      opened = conn() |> get("/invitation/#{link.id}")
      opened |> recycle() |> get(redirected_to(opened))
    end

    # fills in the page's own signup form, and returns the link in the confirmation email
    defp sign_up(link, email) do
      flush_emails()

      page = open_as_visitor(link)
      assert [form] = page |> floki_response() |> Floki.find("#signup-form")
      assert [action] = Floki.attribute(form, "action")
      assert [go] = Floki.attribute(form, "input[name=go]", "value")
      assert [invite] = Floki.attribute(form, "input[name=invite]", "value")

      done =
        page
        |> recycle()
        |> post(action, %{
          "go" => go,
          "invite" => invite,
          "account" => %{
            "email" => %{"email_address" => email},
            "credential" => %{"password" => password()}
          }
        })

      assert [_] = done |> floki_response() |> Floki.find("#signup_success")

      assert_receive {:email, mail}
      [url] = Regex.run(~r{https?://[^\s"<>]+/signup/email/confirm/[^\s"<>]+}, mail.text_body)
      %URI{path: path, query: query} = url |> String.replace("&amp;", "&") |> URI.parse()
      "#{path}?#{query}"
    end

    # in a browser that has none of the session or cookies of the signup. Returns where they are sent once they have a profile
    defp confirm_and_create_profile(confirm_link, username) do
      page = build_conn() |> get(confirm_link)

      assert [action] =
               page |> floki_response() |> Floki.attribute("#confirm-link-form", "action")

      confirmed = page |> recycle() |> post(action)
      assert redirected_to(confirmed) =~ "/switch-user"

      created =
        confirmed
        |> recycle()
        |> post("/create-user", %{
          "user" => %{
            "profile" => %{"name" => username, "summary" => summary()},
            "character" => %{"username" => username}
          },
          "code_of_conduct_consent" => "true"
        })

      {created, redirected_to(created)}
    end

    defp person!(username) do
      assert {:ok, person} = Bonfire.Me.Users.by_username(username)
      person
    end

    # opens the address they were sent to, which lets them in and leads on to the group or event
    defp let_in(conn, landing, object) do
      let_in = conn |> recycle() |> get(landing)
      path = Bonfire.Common.URIs.path(object)
      assert redirected_to(let_in) == path

      let_in |> recycle() |> visit(path)
    end

    test "they are a member once they have a profile, even when their signup took the last use",
         %{
           moderator: moderator,
           group: group
         } do
      link = link!(moderator, group, %{"max_uses" => 1})
      username = username()

      confirm_link = sign_up(link, email())
      assert uses_left(link) == 0

      {conn, landing} = confirm_and_create_profile(confirm_link, username)
      assert landing =~ "/invitation/#{link.id}"

      conn
      |> let_in(landing, group)

      assert Categories.member?(person!(username), group)
      assert uses_left(link) == 0
    end

    if Bonfire.Common.Extend.extension_enabled?(:bonfire_gatherings) do
      test "for an event, they are invited once they have a profile", %{moderator: organiser} do
        {:ok, event} =
          Bonfire.Gatherings.Events.create(
            current_user: organiser,
            boundary: "mentions",
            membership: "invite_only",
            event_attrs: %{
              post_content: %{name: "Seed swap"},
              time_span: %{
                has_beginning: DateTime.add(DateTime.utc_now(), 3600, :second),
                has_end: DateTime.add(DateTime.utc_now(), 7200, :second)
              }
            }
          )

        link = link!(organiser, event)
        username = username()

        {conn, landing} = link |> sign_up(email()) |> confirm_and_create_profile(username)

        refute Bonfire.Boundaries.can?(person!(username), :read, event) == true,
               "control: the event is private, and they aren't invited yet"

        conn
        |> let_in(landing, event)
        |> assert_has("[data-id=event_name], h1, h2, h3", text: "Seed swap")

        assert {:ok, _} =
                 Bonfire.Gatherings.RSVPs.answer(person!(username), event, :going)

        assert uses_left(link) == 4
      end
    end

    test "someone else who opens the address they were sent to sees the ordinary page, and doesn't join",
         %{moderator: moderator, group: group} do
      link = link!(moderator, group)
      username = username()

      {conn, landing} = link |> sign_up(email()) |> confirm_and_create_profile(username)

      account = fake_account!()
      other = fake_user!(account)

      conn(user: other, account: account)
      |> visit(landing)
      |> assert_has("[data-role=accept_invitation]")

      refute Categories.member?(other, group)

      # control: the same address lets in the person who signed up
      let_in(conn, landing, group)
      assert Categories.member?(person!(username), group)
    end

    # opens an address as a browser would, on to the connected page. Returns the conn after the first response. No `recycle/1`, which would sign out a conn that hasn't made a request yet
    defp open(conn, address) do
      opened = get(conn, address)
      path = if opened.status in 301..303, do: redirected_to(opened, opened.status), else: address
      live(opened, path)
      opened
    end

    test "someone who was removed from the group can't come back with the address they were sent to, nor with the confirmation email",
         %{moderator: moderator, group: group} do
      link = link!(moderator, group, %{"max_uses" => 1})
      username = username()

      confirm_link = sign_up(link, email())
      {conn, landing} = confirm_and_create_profile(confirm_link, username)

      conn = open(conn, landing)
      person = person!(username)
      assert Categories.member?(person, group), "control: the first time lets them in"

      assert {:ok, _} = Categories.remove_member(moderator, group, person)
      refute Categories.member?(person, group), "control: they were removed"

      # the address they were sent to, in the same browser and in another
      open(conn, landing)
      refute Categories.member?(person, group)

      other_browser = conn(user: person, account: repo().maybe_preload(person, :account).account)
      open(other_browser, landing)
      refute Categories.member?(person, group)

      %{"go" => go} = confirm_link |> URI.parse() |> Map.get(:query) |> URI.decode_query()
      assert go =~ "token=", "control: the email's address carries the token"

      # the confirmation email again: its button, then the way back it carries, with and without the token
      for browser <- [conn, other_browser] do
        browser |> post(confirm_link) |> open(landing) |> open(go)
        refute Categories.member?(person, group)
      end
    end

    test "someone with two profiles by the time they come back joins with the one they are using, with no second use taken",
         %{moderator: moderator, group: group} do
      link = link!(moderator, group, %{"max_uses" => 1})
      username = username()
      email = email()

      {conn, landing} = link |> sign_up(email) |> confirm_and_create_profile(username)
      other_profile = email |> Accounts.get_by_email() |> fake_user!()

      let_in(conn, landing, group)

      assert Categories.member?(person!(username), group)
      refute Categories.member?(other_profile, group)
      assert uses_left(link) == 0
    end

    test "someone who signs in to an account they already had isn't a member until they press Join",
         %{moderator: moderator, group: group} do
      link = link!(moderator, group)
      password = password()
      account = fake_account!(%{credential: %{password: password}})
      person = fake_user!(account)

      page = open_as_visitor(link)

      assert [form] = page |> floki_response() |> Floki.find("#login-form")
      assert [action] = Floki.attribute(form, "action")
      assert [go] = Floki.attribute(form, "input[name=go]", "value")

      signed_in =
        page
        |> recycle()
        |> post(action, %{
          "go" => go,
          "login_fields" => %{
            "email_or_username" => account.email.email_address,
            "password" => password
          }
        })

      landing = redirected_to(signed_in, 303)
      assert landing =~ "/invitation/#{link.id}"

      session =
        signed_in
        |> recycle()
        |> visit(landing)
        |> assert_has("[data-role=accept_invitation]")

      refute Categories.member?(person, group)

      click_button(session, "[data-role=accept_invitation]", "Join")
      assert Categories.member?(person, group)
      assert uses_left(link) == 4
    end

    test "on an invite-only instance, one link to both the instance and the group starts at the group's invitation and ends in the group",
         %{group: group, moderator: moderator} do
      {:ok, moderator} = Bonfire.Me.Users.make_admin(moderator, skip_boundary_check: true)
      Bonfire.Me.Fake.clear_caches()
      Repatch.patch(Accounts, :instance_is_invite_only?, fn -> true end)

      link = link!(moderator, group, %{"with_signup" => true})
      username = username()

      doc = link |> open_as_visitor() |> floki_response()
      assert [_] = Floki.find(doc, "[data-role=invitation]")
      assert doc |> Floki.find("[data-id=group]") |> Floki.text() =~ "Garden circle"

      {conn, landing} = link |> sign_up(email()) |> confirm_and_create_profile(username)

      conn
      |> let_in(landing, group)

      assert Categories.member?(person!(username), group)
      # one use for both
      assert uses_left(link) == 4
    end

    test "on an invite-only instance, a link to the group alone doesn't offer an account", %{
      group: group,
      moderator: moderator
    } do
      Repatch.patch(Accounts, :instance_is_invite_only?, fn -> true end)

      link = link!(moderator, group)
      doc = link |> open_as_visitor() |> floki_response()

      # the sign-up tab says how to ask for one instead
      assert [_] = Floki.find(doc, "[data-role=invite_only_notice]")
      assert [] = Floki.find(doc, "#signup-form")
      assert [_] = Floki.find(doc, "#login-form")
    end

    test "when someone else takes the last use while they sign up, they get an error and no account is left behind",
         %{moderator: moderator, group: group} do
      link = link!(moderator, group, %{"max_uses" => 1})
      email = email()

      changeset =
        Accounts.changeset(
          :signup,
          %{email: %{email_address: email}, credential: %{password: password()}},
          invite: link.id
        )

      assert changeset.valid?, "control: the link worked when they filled in the form"
      Links.redeem(link)

      assert {:error, _} = Accounts.signup(changeset, invite: link.id)
      refute Accounts.get_by_email(email)
    end

    test "on an open instance, a link that no longer works doesn't stop them signing up", %{
      moderator: moderator,
      group: group
    } do
      link = link!(moderator, group, %{"max_uses" => 0})
      email = email()

      assert {:ok, _} =
               Accounts.signup(
                 %{email: %{email_address: email}, credential: %{password: password()}},
                 invite: link.id
               )

      assert Accounts.get_by_email(email)
    end
  end
end
