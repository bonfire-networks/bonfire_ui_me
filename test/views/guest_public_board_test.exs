defmodule Bonfire.Web.Views.GuestPublicBoardTest do
  @moduledoc """
  What this extension puts on the public pages: the moderators, the introduction, how to join, the auth pages and the people directory.

  The pages themselves are tested in `ember`. The moderators are loaded from the About page and the introduction from its embed, not from the homepage, which a flavour can replace.
  """
  use Bonfire.UI.Me.ConnCase, async: false

  import Bonfire.Common.Extend, only: [extension_enabled?: 1]

  # guest tests check the static render (`get_conn_render`): a guest has no LiveView socket, and `visit` would connect one. Signed-in tests use `visit`

  alias Bonfire.UI.Me.WidgetIntroLive

  # the people line's wording
  doctest Bonfire.UI.Me.WidgetIntroLive

  @intro "/embed/widget/intro?cache=skip"

  setup do
    # both loaders are cached for hours: start every test from the current DB state
    Bonfire.Me.Users.list_declared_moderators(cache: :reset)
    WidgetIntroLive.people(cache: :reset)
    :ok
  end

  describe "the moderators" do
    test "lists public admins linking to their profiles" do
      admin = fake_admin!(fake_account!())
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)

      conn()
      |> get_conn_render("/about")
      |> assert_has(
        "#about-page #mods [data-role=widget-user-row] a[href='/character/#{admin.character.username}']",
        text: admin.profile.name
      )
    end

    test "lists the moderators and not the admins, once the instance has a moderator" do
      admin = fake_admin!(fake_account!())
      moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(fake_account!()))
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)

      conn()
      |> get_conn_render("/about")
      # prove the positive first: the moderator is listed
      |> assert_has(
        "#about-page #mods [data-role=widget-user-row] a[href='/character/#{moderator.character.username}']"
      )
      |> refute_has("#mods a[href='/character/#{admin.character.username}']")
      |> assert_has("#mods [data-role=widget-heading]", text: "Moderators")
    end

    test "a moderator made after the list was first shown appears without refreshing the list" do
      _admin = fake_admin!(fake_account!())
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)

      # the list is cached from here on
      conn() |> get_conn_render("/about") |> assert_has("#mods")

      moderator = fake_user!(fake_account!())
      assert {:ok, _} = Bonfire.Me.Users.make_moderator(moderator, skip_boundary_check: true)

      conn()
      |> get_conn_render("/about")
      |> assert_has("#mods a[href='/character/#{moderator.character.username}']")
    end

    test "lists every admin, however many there are" do
      admins = for _ <- 1..4, do: fake_admin!(fake_account!())
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)
      count = length(Bonfire.Me.Users.list_declared_moderators())
      assert count >= 4

      session =
        conn()
        |> get_conn_render("/about")
        # a row each, none collapsed
        |> assert_has("#mods [data-role=widget-user-row]", count: count)

      for admin <- admins do
        assert_has(session, "#mods a[href='/character/#{admin.character.username}']")
      end
    end

    test "hides the admins section when admins are hidden from guests" do
      _admin = fake_admin!(fake_account!())
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)

      # prove the positive first
      conn() |> get_conn_render("/about") |> assert_has("#mods")

      Process.put([:bonfire_ui_me, Bonfire.UI.Me.WidgetUsersLive, :show_guests], false)

      conn()
      |> get_conn_render("/about")
      |> assert_has("#about-page")
      |> refute_has("#mods")
    end

    test "an admin choosing to show them only to signed-in people hides them from guests" do
      account = fake_account!()
      admin = fake_admin!(account)
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)

      # instance settings are mirrored into the global Application env, which the sandbox doesn't roll back
      on_exit(fn ->
        Bonfire.Common.Config.delete([Bonfire.Me.Users, :show_moderators_to], :bonfire_me)
      end)

      conn()
      |> get_conn_render("/about")
      |> assert_has("#mods")

      # declared at its read site, so its row is on the generated Registration page
      keys =
        Bonfire.Common.ConfigSettingsRegistry.in_category(:registration, :instance,
          skip_boundary_check: true
        )
        |> Enum.find_value(fn {keys, _declaration, _access} ->
          if List.last(keys) == :show_moderators_to, do: keys
        end)

      {:ok, view, _html} =
        live(conn(user: admin, account: account), "/settings/instance/registration")

      view
      |> element("form[data-scope=#{Bonfire.UI.Common.DeclaredSettingLive.dom_id(keys)}]")
      |> render_change(
        keys
        |> Bonfire.Common.Settings.LiveHandler.input_name()
        |> Enum.join()
        |> Kernel.<>("=users")
        |> Plug.Conn.Query.decode()
      )

      assert Bonfire.Common.Config.get([Bonfire.Me.Users, :show_moderators_to], nil) in [
               :users,
               "users"
             ],
             "the form saves the choice as the instance's setting"

      refute Bonfire.Me.Users.moderators_visible?(nil), "the context reads it for visitors"

      conn()
      |> get_conn_render("/about")
      |> refute_has("#mods")
    end

    test "an instance that shows its moderators only to signed-in people shows them to no visitor, anywhere" do
      # the widget on its own too, as other sites embed it
      pages = ["/about", "/embed/widget/mods?cache=skip"]

      # the pages seen before there is any moderator, so a widget keeping its own copy of the list would go on showing none
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)
      for page <- pages, do: conn() |> get_conn_render(page)

      _admin = fake_admin!(fake_account!())
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)

      for page <- pages, do: conn() |> get_conn_render(page) |> assert_has("#mods")

      Process.put([:bonfire_me, Bonfire.Me.Users, :show_moderators_to], :users)

      for page <- pages, do: conn() |> get_conn_render(page) |> refute_has("#mods")
    end

    test "an instance that shows its moderators to nobody hides them from signed-in people too" do
      _admin = fake_admin!(fake_account!())
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)
      account = fake_account!()
      me = fake_user!(account)

      conn(user: me, account: account)
      |> visit("/about")
      |> assert_has("#mods")

      Process.put([:bonfire_me, Bonfire.Me.Users, :show_moderators_to], :nobody)

      conn(user: me, account: account)
      |> visit("/about")
      |> refute_has("#mods")
    end
  end

  describe "the introduction" do
    test "the people line is part of the introduction widget" do
      conn()
      |> get_conn_render(@intro)
      |> assert_has("[data-widget-id=intro] #community-glance [data-role=joining]")
    end

    test "the people line shows the newest members' faces and names when guests may see the directory" do
      Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :guests)
      _older = fake_user!(fake_account!(), %{name: "Teodor"})
      _newest = fake_user!(fake_account!(), %{name: "Mara"})
      WidgetIntroLive.people(cache: :reset)

      conn()
      |> get_conn_render(@intro)
      |> assert_has("#community-glance [data-role=people-faces] img")
      # the only two members, newest first, so both are named
      |> assert_has("#community-glance [data-role=people-here]", text: "Mara and Teodor are here")
    end

    test "the people line gives only the count when guests may not see the directory" do
      Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :users)
      _user = fake_user!(fake_account!(), %{name: "Mara"})
      WidgetIntroLive.people(cache: :reset)

      conn()
      |> get_conn_render(@intro)
      |> refute_has("#community-glance [data-role=people-faces]")
      |> refute_has("#community-glance", text: "Mara")
      # the count alone ("1 person", "N people"), never a name
      |> assert_has("#community-glance [data-role=people-here]")
    end

    test "the people line leaves out the number when the instance hides its member count" do
      Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :guests)
      Repatch.patch(Bonfire.Me.Users, :maybe_count, [mode: :shared], fn _show -> nil end)
      _user = fake_user!(fake_account!(), %{name: "Mara"})
      WidgetIntroLive.people(cache: :reset)

      conn()
      |> get_conn_render(@intro)
      |> assert_has("#community-glance [data-role=people-here]", text: "and others are here")
    end

    test "an admin's welcome text shows as markdown, with headings, links and images" do
      account = fake_account!()
      admin = fake_admin!(account)
      keys = [:ui, :theme, :instance_welcome, :description]

      # instance settings are mirrored into the global Application env, which the sandbox doesn't roll back
      on_exit(fn ->
        if Bonfire.Common.Config.get(keys, nil) do
          [otp_app | keys] = Bonfire.Common.Config.keys_tree(keys)
          Bonfire.Common.Config.delete(keys, otp_app)
        end
      end)

      # its row on the generated Identity page
      row =
        "form[data-scope='#{Bonfire.UI.Common.DeclaredSettingLive.dom_id(Bonfire.Common.Config.keys_tree(keys))}']"

      conn(user: admin, account: account)
      |> visit("/settings/instance/identity")
      |> within(row, fn session ->
        session
        |> fill_in("Welcome text",
          with:
            "## Start here\n\nRead [the guide](https://welcome.example.local/guide).\n\n![Our hall](https://welcome.example.local/hall.png)"
        )
        |> click_button("Save")
      end)

      conn()
      |> get_conn_render(@intro)
      |> assert_has("#about-description h2", text: "Start here")
      |> assert_has("#about-description a[href='https://welcome.example.local/guide']",
        text: "the guide"
      )
      |> assert_has("#about-description img[src='https://welcome.example.local/hall.png']")
    end
  end

  describe "joining, on the guest About page" do
    test "keeps account creation in navigation when signups are open" do
      invite_only(false)

      conn()
      |> get_conn_render("/about")
      |> refute_has("#community-joining[data-role=signup-closed-note]")
      |> assert_has("#guest-board-signin", text: "Sign in")
      |> assert_has("#guest-board-signup[href='/signup']", text: "Sign up")
      |> refute_has("#dock-signup-action")
    end

    test "does not offer account creation on invite-only instances" do
      invite_only(true)

      conn()
      |> get_conn_render("/about")
      |> assert_has("#community-joining[data-role=signup-closed-note]",
        text: "by invitation only"
      )
      |> assert_has("#guest-board-signin[href='/login']", text: "Sign in")
      |> refute_has("#guest-board-signup")
      |> refute_has("#dock-signup-action")
      |> refute_has("#dock-login-action")
    end

    test "an instance that takes sign-ups from certain email domains does not say it is by invitation only" do
      # the instance is not invite-only: people with an eligible address can sign up, so the note names the real rule
      Repatch.patch(Bonfire.Me.Accounts, :signup_credentials_active?, [mode: :shared], fn ->
        true
      end)

      conn()
      |> get_conn_render("/about")
      |> assert_has("#community-joining[data-role=signup-closed-note]",
        text: "limited to certain email domains or sign-in services"
      )
      |> refute_has("#community-joining[data-role=signup-closed-note]",
        text: "by invitation only"
      )
    end

    # new accounts are created on another site (an external sign-up page, as with Ghost)
    defp with_external_signup_page do
      # a contact is set too: the sign-up page wins, since that is where an account comes from
      with_invite_contact()

      Repatch.patch(Bonfire.UI.Me.LoginLive, :external_signup_url, [mode: :shared], fn ->
        "https://jacobin.de/join"
      end)
    end

    test "with an external sign-up page, the About note says where and links there" do
      with_external_signup_page()

      conn()
      |> get_conn_render("/about")
      |> assert_has(
        "#community-joining[data-role=signup-closed-note] a[href='https://jacobin.de/join']",
        text: "New accounts are created on jacobin.de"
      )
      |> refute_has("#community-joining[data-role=signup-closed-note]",
        text: "by invitation only"
      )
    end

    test "with an external sign-up page, About's header Sign up links to it, not to a request for an invite" do
      with_external_signup_page()

      conn()
      |> get_conn_render("/about")
      |> assert_has("#guest-board-signin[href='/login']", text: "Sign in")
      |> assert_has("#guest-board-signup[href='https://jacobin.de/join']", text: "Sign up")
      |> refute_has("#guest-board-signup", text: "Request an invite")
      |> refute_has("#guest-board a[href^='mailto:']")
    end

    # an instance that doesn't federate can't be messaged from another one, so the guest is left with the sign-up link
    test "with an external sign-up page and federation off, the About buttons are only the sign-up link" do
      with_external_signup_page()
      Process.put(:federating, false)

      conn()
      |> get_conn_render("/about")
      |> assert_has("#guest-board-signup[href='https://jacobin.de/join']", text: "Sign up")
      |> refute_has("#about-page a", text: "Message the moderators")
    end

    test "offers an invitation action in the header when a contact is configured" do
      with_invite_contact()

      conn()
      |> get_conn_render("/about")
      |> assert_has("#community-joining[data-role=signup-closed-note]",
        text: "by invitation only"
      )
      # the action writes to the contact itself, instead of sending the visitor on to another "Request an invite"
      |> assert_has("#guest-board-signup[href^='mailto:invites@example.org']",
        text: "Request an invite"
      )
      # messaging the moderators is their widget's, not repeated beside the invitation
      |> refute_has("#about-page header a[href^='/remote_interaction?type=message']")
    end

    test "with no contact configured there is no invitation mail link, but moderators can still be messaged" do
      invite_only(true)

      _admin = fake_admin!(fake_account!())
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)

      conn()
      |> get_conn_render("/about")
      |> refute_has("#guest-board-signup")
      # from the moderators widget, the one place that offers it
      |> assert_has(
        "#about-page #mods a[href^='/remote_interaction?type=message'][aria-label='Message the moderators']"
      )
      |> refute_has("#about-page header a[href^='/remote_interaction?type=message']")
    end
  end

  describe "auth pages" do
    test "log in sits in the board's form sheet, without the tabs and with only Sign up in the masthead" do
      invite_only(false)

      conn()
      |> get_conn_render("/login")
      |> assert_has("#guest-board #login h1[data-role=page-title]", text: "Sign in")
      |> assert_has("#login #login-form")
      |> refute_has("#guest-board-nav")
      # the form's button is the page's action, so the masthead only offers the other route
      |> refute_has("#guest-board-signin")
      |> assert_has("#guest-board-signup[href='/signup']", text: "Sign up")
      |> assert_has("#guest-board-footer a[href='/privacy']")
    end

    test "sign up only offers Log in in the masthead" do
      invite_only(false)
      without_community_rules()

      conn()
      |> get_conn_render("/signup")
      |> assert_has("#guest-board #signup h1[data-role=page-title]", text: "Sign up")
      |> assert_has("#guest-board-signin[href='/login']")
      |> refute_has("#guest-board-signup")
    end

    test "sign up without community rules shows just the form" do
      without_community_rules()

      conn()
      |> get_conn_render("/signup")
      |> assert_has("#signup #signup-form")
      |> refute_has("#signup #community-rules")
    end

    # not every flavour has community rules
    if extension_enabled?(:bonfire_community_rules) do
      test "sign up lists the community rules above the form, as on About" do
        Repatch.patch(
          Bonfire.CommunityRules,
          :get_instance_rules_sections,
          [mode: :shared],
          fn _opts ->
            [
              %{
                sections: [
                  %{
                    rules: for(name <- ~w(One Two Three Four Five Six Seven), do: %{name: name})
                  }
                ]
              }
            ]
          end
        )

        conn()
        |> get_conn_render("/signup")
        |> assert_has("#signup #community-rules h2", text: "Community rules")
        |> assert_has("#signup #community-rules li", text: "Seven")
        |> assert_has("#signup #community-rules [data-role=show-all]", text: "Show all 7 rules")
        |> assert_has("#signup #community-rules a[href='/conduct']",
          text: "Read the full code of conduct"
        )
        |> assert_has("#signup #signup-form label", text: "Email address")
        |> assert_has("#signup #signup-form label", text: "Choose a password")
      end
    end

    test "forgot password heads the form sheet with its own state's title, without the tabs" do
      conn()
      |> get_conn_render("/login/forgot-password")
      |> assert_has("#guest-board #forgot-password h1[data-role=page-title]")
      |> refute_has("#guest-board-nav")
      |> assert_has("#guest-board-footer a[href='/privacy']")
    end

    test "a signed-in account changing its password gets the masthead without tabs or actions" do
      account = fake_account!()
      user = fake_user!(account)

      conn(user: user, account: account)
      |> visit("/account/password/change")
      |> assert_has("#guest-board #change-password h1[data-role=page-title]",
        text: "Change your password"
      )
      |> assert_has("#change-password-form")
      |> refute_has("#guest-board-nav")
      |> refute_has("#guest-board-signin")
      |> assert_has("#guest-board-footer")
    end
  end

  describe "people directory" do
    test "renders the board listing users for guests, with People as the current nav item" do
      Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :guests)
      user = fake_user!(fake_account!())

      conn()
      |> get_conn_render("/users")
      |> assert_has("#guest-board #guest-board-sheet h1[data-role=page-title]",
        text: "Users directory"
      )
      |> assert_has("#guest-board-nav a[aria-current=page]", text: "People")
      |> assert_has("#guest-people [data-role=person-row]", text: user.profile.name)
      |> refute_has("[data-id=right_nav_and_widgets]")
    end

    test "keeps the regular layout for signed-in users" do
      Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :users)
      account = fake_account!()

      conn(user: fake_user!(account), account: account)
      |> visit("/users")
      |> refute_has("#guest-board")
      |> assert_has("[data-id=main_section]")
    end
  end

  defp invite_only(bool) do
    Repatch.patch(Bonfire.Me.Accounts, :instance_is_invite_only?, [mode: :shared], fn -> bool end)
  end

  defp with_invite_contact do
    invite_only(true)

    Process.put(
      [:bonfire, :ui, :theme, :instance_welcome, :invite_contact_email],
      "invites@example.org"
    )
  end

  # a flavour without the community rules extension has none to begin with
  defp without_community_rules do
    if extension_enabled?(:bonfire_community_rules) do
      Repatch.patch(
        Bonfire.CommunityRules,
        :get_instance_rules_sections,
        [mode: :shared],
        fn _opts -> [] end
      )
    end
  end
end
