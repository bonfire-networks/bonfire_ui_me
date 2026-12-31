defmodule Bonfire.UI.Me.SignupController.Test do
  use Bonfire.UI.Me.ConnCase, async: false
  use Repatch.ExUnit

  test "form renders" do
    conn = conn()
    conn = get(conn, "/signup")
    doc = floki_response(conn)
    assert [form] = Floki.find(doc, "#signup-form")
    assert [_] = Floki.find(form, "input[type='email']")
    assert [_, _] = Floki.find(form, "input[type='password']")
    assert [_] = Floki.find(form, "button[type='submit']")
    assert [] = Floki.find(doc, "#dock-login-action")
  end

  test "each password field has a show/hide button beside it, wired to that input" do
    doc = conn() |> get("/signup") |> floki_response()
    inputs = Floki.find(doc, "#signup-form input[type='password']")
    toggles = Floki.find(doc, "#signup-form [data-role=toggle_password_visibility]")

    assert length(inputs) == 2

    assert Enum.map(toggles, &Floki.attribute(&1, "aria-controls")) ==
             Enum.map(inputs, &Floki.attribute(&1, "id"))

    for toggle <- toggles do
      assert Floki.attribute(toggle, "type") == ["button"]
      assert Floki.attribute(toggle, "aria-label") == ["Show password"]
    end

    assert Enum.flat_map(inputs, &Floki.attribute(&1, "name")) ==
             ["account[credential][password]", "account[credential][password_confirmation]"]

    assert Enum.all?(inputs, &(Floki.attribute(&1, "autocomplete") == ["new-password"]))
  end

  describe "signup page with a trusted sign-in service" do
    setup do
      # an existing account, so the first-account bypass doesn't wave the signup through
      fake_account!()

      Process.put([:bonfire_open_id, :oauth2_providers],
        github: [display_name: "GitHub", redirect_uri: "/openid/client/github"]
      )

      Process.put([:bonfire_me, Bonfire.Me.Accounts, :trusted_signup_providers], [:github])
      :ok
    end

    test "offers the trusted service's sign-in button" do
      doc = get(conn(), "/signup") |> floki_response()

      assert [_] = Floki.find(doc, "[data-role=signup_not_allowed]")
      assert [_] = Floki.find(doc, "a[href='/openid/client/github']")
    end
  end

  describe "SSO signup, called the way the OAuth callback calls it" do
    setup do
      # an existing account, so the first-account bypass doesn't wave the signup through
      fake_account!()
      Process.put([:bonfire_me, Bonfire.Me.Accounts, :trusted_signup_providers], [:github])
      :ok
    end

    test "a trusted provider's signup succeeds when the provider is passed in opts, with nothing in the session" do
      email = "u#{System.unique_integer([:positive])}@anywhere.test"

      assert {:ok, _conn} =
               conn()
               |> Plug.Test.init_test_session(%{})
               |> Bonfire.UI.Me.SignupController.attempt(%{openid_email: email}, %{},
                 must_confirm?: false,
                 open_id_provider: {:github, nil}
               )

      assert Bonfire.Me.Accounts.get_by_email(email)
    end
  end

  describe "required fields" do
    test "missing both" do
      conn = conn()
      conn = post(conn, "/signup", %{"account" => %{}})
      doc = floki_response(conn)
      assert [signup] = Floki.find(doc, "#signup")
      assert Floki.text(signup) =~ "error occurred"
      assert [form] = Floki.find(signup, "#signup-form")
      assert [_] = Floki.find(form, "input[type='email']")
      assert [_, _] = Floki.find(form, "input[type='password']")
      assert [_] = Floki.find(form, "button[type='submit']")
    end

    test "missing password" do
      conn = conn()
      email = email()

      conn =
        post(conn, "/signup", %{
          "account" => %{"email" => %{"email_address" => email}}
        })

      doc = floki_response(conn)
      assert [signup] = Floki.find(doc, "#signup")
      assert Floki.text(signup) =~ "error occurred"
      assert [form] = Floki.find(signup, "#signup-form")
      assert [_, _] = Floki.find(form, "input[type='password']")

      # assert [password_error] = Floki.find(form, "span.invalid-feedback[phx-feedback-for='signup-form_password']")
      assert [_] = Floki.find(form, "button[type='submit']")
    end

    test "missing email" do
      conn = conn()
      password = password()

      conn =
        post(conn, "/signup", %{
          "account" => %{"credential" => %{"password" => password}}
        })

      doc = floki_response(conn)
      assert [signup] = Floki.find(doc, "#signup")
      assert Floki.text(signup) =~ "error occurred"
      assert [form] = Floki.find(signup, "#signup-form")
      assert [_] = Floki.find(form, "input[type='email']")

      # assert [email_error] = Floki.find(form, "span.invalid-feedback[phx-feedback-for='signup-form_email']")
      assert [_] = Floki.find(form, "button[type='submit']")
    end
  end

  setup do
    Bonfire.Me.Fake.clear_caches()
    # Set bypass key so that nil != "key" is true, forcing email confirmation
    System.put_env("INVITE_KEY_EMAIL_CONFIRMATION_BYPASS", "test_bypass_key")

    on_exit(fn ->
      System.delete_env("INVITE_KEY_EMAIL_CONFIRMATION_BYPASS")
    end)

    :ok
  end

  test "can signup" do
    #  create a first user since confirmation otherwise not required
    fake_user!()
    conn = conn()
    email = email()
    password = password()

    conn =
      post(conn, "/signup", %{
        "account" => %{
          "email" => %{"email_address" => email},
          "credential" => %{"password" => password}
        }
      })

    doc = floki_response(conn)
    assert [signup] = Floki.find(doc, "#signup")
    assert [p] = Floki.find(doc, "#signup_success")
    assert Floki.text(p) =~ ~r/confirm your email/s
    assert [] = Floki.find(doc, "#signup-form")
  end

  describe "invite handling" do
    setup do
      # Create an admin user who can create invites
      some_account = fake_account!()

      {:ok, admin_user} =
        fake_user!(some_account)
        |> Bonfire.Me.Users.make_admin(skip_boundary_check: true)

      Bonfire.Me.Fake.clear_caches()

      # Create a valid invite
      {:ok, invite} =
        Bonfire.Invite.Links.create(admin_user, %{
          "max_uses" => 3,
          "max_days_valid" => 7
        })

      # Patch function to simulate invite-only instance
      Repatch.patch(Bonfire.Me.Accounts, :instance_is_invite_only?, fn -> true end)

      %{invite: invite, admin_user: admin_user}
    end

    @dead_invite_text "This invite link has expired or has already been used."
    @generic_text "This community is invitation-based"

    defp invite_notice(path) do
      doc = conn() |> get(path) |> floki_response()

      assert [notice] = Floki.find(doc, "[data-role=invite_only_notice]")
      assert [] = Floki.find(doc, "#signup-form")
      notice
    end

    defp with_invite_contact do
      Process.put(
        [:bonfire, :ui, :theme, :instance_welcome, :invite_contact_email],
        "invites@example.org"
      )
    end

    test "an expired invite says so, and offers to ask for a new one" do
      with_invite_contact()

      # an invite's age is read from its id
      ten_days_ago = Bonfire.Common.DatesTimes.past(10, :day)

      invite =
        %Bonfire.InviteLink{id: Bonfire.Common.DatesTimes.generate_ulid(ten_days_ago)}
        |> Bonfire.InviteLink.changeset(%{"max_uses" => 5, "max_days_valid" => 2})
        |> Bonfire.Common.Repo.insert!()

      notice = invite_notice("/signup?invite=#{invite.id}")

      assert Floki.text(notice) =~ @dead_invite_text
      assert Floki.text(notice) =~ "You can still ask for a new one."
      refute Floki.text(notice) =~ @generic_text

      assert [_] =
               Floki.find(
                 notice,
                 "[data-role=request_invite][href^='mailto:invites@example.org']"
               )
    end

    test "an invite that doesn't exist gets the same notice as one that expired" do
      for id <- [Needle.ULID.generate(), "not-an-id"] do
        notice = invite_notice("/signup?invite=#{id}")

        assert Floki.text(notice) =~ @dead_invite_text
        refute Floki.text(notice) =~ @generic_text
        # no contact is set, so there is only the general advice
        assert Floki.text(notice) =~ "Contact an administrator"
      end
    end

    test "a dead invite offers the external sign-up page, when there is one", %{
      admin_user: admin_user
    } do
      with_invite_contact()

      Repatch.patch(Bonfire.UI.Me.LoginLive, :external_signup_url, [mode: :shared], fn ->
        "https://example.org/join"
      end)

      {:ok, invite} = Bonfire.Invite.Links.create(admin_user, %{"max_uses" => 1})
      {1, _} = Bonfire.Invite.Links.redeem(invite)

      notice = invite_notice("/signup?invite=#{invite.id}")

      assert [link] = Floki.find(notice, "[data-role=request_invite]")
      assert Floki.attribute(link, "href") == ["https://example.org/join"]
      assert Floki.text(link) =~ "Sign up"
    end

    test "an invite that has no uses left gets the invite-only notice, not the form", %{
      admin_user: admin_user
    } do
      {:ok, invite} = Bonfire.Invite.Links.create(admin_user, %{"max_uses" => 1})
      {1, _} = Bonfire.Invite.Links.redeem(invite)
      refute Bonfire.Invite.Links.redeemable?(invite.id)

      doc = conn() |> get("/signup?invite=#{invite.id}") |> floki_response()

      assert [notice] = Floki.find(doc, "[data-role=invite_only_notice]")
      assert [] = Floki.find(doc, "#signup-form")
      assert Floki.text(notice) =~ @dead_invite_text
      refute Floki.text(notice) =~ @generic_text
    end

    test "stores real invite code from params in session", %{invite: invite} do
      conn = conn()
      invite_id = invite.id

      conn = get(conn, "/signup?invite=#{invite_id}")

      # Check that invite is stored in session
      assert get_session(conn, :invite) == invite_id

      # Form should still render
      doc = floki_response(conn)
      assert [_form] = Floki.find(doc, "#signup-form")
    end

    test "a later visit to /signup, without the invite in the URL, still uses the invite stored in the session",
         %{invite: invite} do
      conn = conn() |> get("/signup?invite=#{invite.id}")
      assert get_session(conn, :invite) == invite.id

      doc = conn |> recycle() |> get("/signup") |> floki_response()

      # the positive first: the form is there, so the missing notice is not the page failing to render
      assert [_form] = Floki.find(doc, "#signup-form")
      assert [] = Floki.find(doc, "[data-role=invite_only_notice]")
    end

    test "a visit with no invite anywhere still gets the invite-only notice" do
      notice = invite_notice("/signup")

      assert Floki.text(notice) =~ @generic_text
      refute Floki.text(notice) =~ @dead_invite_text
    end

    # ORCID does not share an email address unless the person made theirs public, so most ORCID sign-ins arrive here
    defp come_back_from_orcid_with_no_email(conn) do
      conn |> come_back_from_orcid(%{}) |> floki_response()
    end

    # `claims` are what the sign-in service tells us about the person, on top of who they are
    defp come_back_from_orcid(conn, claims) do
      Process.put([:bonfire_open_id, :openid_connect_providers],
        orcid: %{
          discovery_document_uri: "https://orcid.org/.well-known/openid-configuration",
          client_id: "id",
          client_secret: "secret",
          redirect_uri: "http://localhost:4000/openid/client/orcid",
          scope: "openid",
          display_name: "ORCID"
        }
      )

      Repatch.patch(OpenIDConnect, :fetch_tokens, fn _provider, _params ->
        {:ok, %{"id_token" => "token", "access_token" => "access"}}
      end)

      Repatch.patch(OpenIDConnect, :verify, fn _provider, _token ->
        {:ok,
         Map.merge(
           %{
             "iss" => "https://orcid.org",
             "sub" => "0000-0002-1825-0097",
             "name" => "A Person",
             # the service echoes the nonce it was sent
             "nonce" => Process.get(:oidc_nonce)
           },
           claims
         )}
      end)

      Repatch.patch(OpenIDConnect, :authorization_uri, fn _provider, _redirect_uri, params ->
        Process.put(:oidc_nonce, params["nonce"])
        {:ok, "https://orcid.org/authorize?" <> URI.encode_query(params)}
      end)

      # the sign-in must have been started in this browser, as the answer is checked against what was sent
      started = conn |> recycle() |> get("/openid/client/orcid")
      [location] = Plug.Conn.get_resp_header(started, "location")
      %{"state" => state} = location |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()

      started
      |> recycle()
      |> get("/openid/client/orcid?code=c&state=#{state}")
    end

    test "finishing the sign-up from the page that asks for an email creates the account and spends the invite",
         %{invite: invite} do
      email = email()

      callback =
        conn() |> get("/signup?invite=#{invite.id}") |> come_back_from_orcid(%{})

      assert Floki.text(floki_response(callback)) =~ "finish signing up"

      done =
        callback
        |> recycle()
        |> post("/signup", %{"account" => %{"email" => %{"email_address" => email}}})

      assert %{} = Bonfire.Me.Accounts.get_by_email(email)
      {:ok, updated_invite} = Bonfire.Invite.Links.get(invite.id)
      assert updated_invite.max_uses == 2

      # no confirmation needed, as the sign-in service vouches for them: they are signed in and sent on to pick a profile
      assert redirected_to(done, 303) =~ "/switch-user"
    end

    test "a sign-in service that shares an email signs the person up from the callback and spends the invite",
         %{invite: invite} do
      email = email()

      conn()
      |> get("/signup?invite=#{invite.id}")
      |> come_back_from_orcid(%{"email" => email})

      assert %{} = Bonfire.Me.Accounts.get_by_email(email)
      {:ok, updated_invite} = Bonfire.Invite.Links.get(invite.id)
      assert updated_invite.max_uses == 2
    end

    if Bonfire.Common.Extend.extension_enabled?(:bonfire_classify) do
      for shares_email? <- [true, false] do
        test "signing up with a link to a group, through a sign-in service that #{if shares_email?, do: "shares", else: "doesn't share"} an email, leads back to the group's invitation, which lets them in",
             %{admin_user: admin_user} do
          Process.put(:federating, false)

          group =
            Bonfire.Classify.Simulate.fake_group!(admin_user, %{
              name: "Garden circle",
              membership: "invite_only"
            })

          claims = if unquote(shares_email?), do: %{"email" => email()}, else: %{}

          {:ok, link} =
            Bonfire.Invite.Links.create(admin_user, %{"max_uses" => 1, "with_signup" => true},
              object: group
            )

          callback =
            conn()
            |> get("/signup/invitation/#{link.id}?go=/invitation/#{link.id}")
            |> come_back_from_orcid(claims)

          # with no email from the service, a page asks for one first
          signed_up =
            if claims == %{},
              do:
                callback
                |> recycle()
                |> post("/signup", %{"account" => %{"email" => %{"email_address" => email()}}}),
              else: callback

          assert redirected_to(signed_up, 303) =~ "/switch-user"

          username = username()

          created =
            signed_up
            |> recycle()
            |> post("/create-user", %{
              "user" => %{
                "profile" => %{"name" => username, "summary" => summary()},
                "character" => %{"username" => username}
              },
              "code_of_conduct_consent" => "true"
            })

          landing = redirected_to(created)
          assert landing =~ "/invitation/#{link.id}"

          assert created |> recycle() |> get(landing) |> redirected_to() ==
                   Bonfire.Common.URIs.path(group)

          assert {:ok, person} = Bonfire.Me.Users.by_username(username)
          assert Bonfire.Classify.Categories.member?(person, group)
        end
      end
    end

    test "coming back from a sign-in service that shares no email, the invite in the session still counts",
         %{invite: invite} do
      doc = conn() |> get("/signup?invite=#{invite.id}") |> come_back_from_orcid_with_no_email()

      # the positive first: this is the page that asks for the email
      assert Floki.text(doc) =~ "finish signing up"
      assert [_form] = Floki.find(doc, "#signup-form")
      assert [] = Floki.find(doc, "[data-role=invite_only_notice]")
      # they sign in through the service, so a password is only an extra, folded away
      assert_optional_password(doc)
    end

    # an instance that signs people in by email link: a password is something they may add, not something asked of them
    defp with_passwordless_login,
      do: Process.put([:bonfire_ui_me, :login, :passwordless_only], true)

    defp assert_optional_password(doc) do
      assert [details] = Floki.find(doc, "#signup-form details[data-role=optional_password]")
      # closed until they choose to open it
      assert [] = Floki.attribute(details, "open")
      assert Floki.text(Floki.find(details, "summary")) =~ "Set a password (optional)"
      assert [_, _] = Floki.find(details, "input[type=password]")
      assert [] = Floki.find(doc, "#signup-form input[type=password][required]")
    end

    test "with email-link sign-in, the invite link's form folds the password away as optional",
         %{invite: invite} do
      with_passwordless_login()

      doc = conn() |> get("/signup/invitation/#{invite.id}") |> floki_response()

      # the positive first: this is the sign-up form, not the invite-only notice
      assert [_form] = Floki.find(doc, "#signup-form")
      assert_optional_password(doc)
    end

    test "with email-link sign-in, an invite signup with no password creates the account and spends the invite",
         %{invite: invite} do
      with_passwordless_login()
      email = email()

      conn()
      |> get("/signup/invitation/#{invite.id}")
      |> recycle()
      |> post("/signup", %{"account" => %{"email" => %{"email_address" => email}}})

      assert %{} = account = Bonfire.Me.Accounts.get_by_email(email)
      refute Bonfire.Me.Accounts.account_has_password?(account)
      {:ok, updated_invite} = Bonfire.Invite.Links.get(invite.id)
      assert updated_invite.max_uses == 2
    end

    test "with email-link sign-in, someone who chooses a password still gets it", %{
      invite: invite
    } do
      with_passwordless_login()
      email = email()
      password = password()

      conn()
      |> get("/signup/invitation/#{invite.id}")
      |> recycle()
      |> post("/signup", %{
        "account" => %{
          "email" => %{"email_address" => email},
          "credential" => %{"password" => password, "password_confirmation" => password}
        }
      })

      assert %{} = account = Bonfire.Me.Accounts.get_by_email(email)
      assert Bonfire.Me.Accounts.account_has_password?(account)
    end

    test "coming back from a sign-in service that shares no email, with no invite, is still told it is invite-only" do
      doc = conn() |> come_back_from_orcid_with_no_email()

      assert [_] = Floki.find(doc, "[data-role=invite_only_notice]")
      assert [] = Floki.find(doc, "#signup-form")
    end

    test "uses real invite from session during signup on invite-only instance", %{invite: invite} do
      conn = conn()
      invite_id = invite.id
      email = email()
      password = password()

      # First, visit signup with invite to store it in session
      conn = get(conn, "/signup?invite=#{invite_id}")
      assert get_session(conn, :invite) == invite_id

      # Then attempt signup
      conn =
        post(conn, "/signup", %{
          "account" => %{
            "email" => %{"email_address" => email},
            "credential" => %{"password" => password}
          }
        })

      # Should succeed because valid invite was in session
      doc = floki_response(conn)
      assert [_success] = Floki.find(doc, "#signup_success")
      assert [] = Floki.find(doc, "#signup-form")

      # Verify the function was called
      assert Repatch.called?(Bonfire.Me.Accounts, :instance_is_invite_only?, 0)

      # Verify invite was actually redeemed (uses decreased by 1)
      {:ok, updated_invite} = Bonfire.Invite.Links.get(invite_id)
      # was 3, now 2
      assert updated_invite.max_uses == 2
    end

    test "signup fails on invite-only instance with a made-up invite" do
      email = email()

      for invite <- [Needle.ULID.generate(), "not-an-id"] do
        doc =
          conn()
          |> get("/signup?invite=#{invite}")
          |> post("/signup", %{
            "account" => %{
              "email" => %{"email_address" => email},
              "credential" => %{"password" => password()}
            }
          })
          |> floki_response()

        assert [] = Floki.find(doc, "#signup_success")
        refute Bonfire.Me.Accounts.get_by_email(email)
      end
    end

    test "signup fails on invite-only instance without invite" do
      conn = conn()
      email = email()
      password = password()

      conn =
        post(conn, "/signup", %{
          "account" => %{
            "email" => %{"email_address" => email},
            "credential" => %{"password" => password}
          }
        })

      # Should fail without invite
      doc = floki_response(conn)
      assert [signup] = Floki.find(doc, "#signup")
      assert Floki.text(signup) =~ "error occurred"
      assert [_form] = Floki.find(doc, "#signup-form")

      # Verify the function was called
      assert Repatch.called?(Bonfire.Me.Accounts, :instance_is_invite_only?, 0)
    end

    # Reported by a client: participants invited to a workshop were told
    # "the e-mail address has already been taken" on every attempt, even though
    # (as far as the admin could see) no such account existed.
    test "a second signup with an unconfirmed email shows the same page as a fresh signup and resends the confirmation",
         %{
           invite: invite
         } do
      email = email()
      password = password()

      account_attrs = %{
        "account" => %{
          "email" => %{"email_address" => email},
          "credential" => %{"password" => password}
        }
      }

      # first attempt via the invite link succeeds
      conn =
        conn()
        |> get("/signup?invite=#{invite.id}")
        |> post("/signup", account_attrs)

      assert [_success] = Floki.find(floki_response(conn), "#signup_success")
      flush_emails()

      # second attempt (fresh browser, same invite link, same email)
      conn =
        conn()
        |> get("/signup?invite=#{invite.id}")
        |> post("/signup", account_attrs)

      doc = floki_response(conn)

      # the same page as a fresh signup: nothing tells that the address already has an account
      assert [_success] = Floki.find(doc, "#signup_success")
      assert [] = Floki.find(doc, "[data-role='email_confirmation_required']")
      assert [] = Floki.find(doc, "[data-role='request_confirmation_link']")
      refute Floki.text(doc) =~ "has already been taken"

      # ...and the confirmation mail goes to that address again
      assert_confirmation_mail_sent(email)
    end

    defp flush_emails do
      receive do
        {:email, _} -> flush_emails()
      after
        0 -> :ok
      end
    end

    # the mail is sent in the background
    defp assert_confirmation_mail_sent(address) do
      assert_receive {:email, %{to: to}}, 2_000
      assert Enum.any?(to, fn {_name, to_address} -> to_address == address end)
    end

    # The likeliest way the invisible account gets there in the first place:
    # the account is inserted and committed *before* the confirmation email is
    # sent, so any mailer failure reports an error to the person signing up
    # while leaving their email address permanently claimed.
    test "a failed confirmation email keeps the account and offers confirmation recovery", %{
      invite: invite
    } do
      email = email()
      password = password()

      account_attrs = %{
        "account" => %{
          "email" => %{"email_address" => email},
          "credential" => %{"password" => password}
        }
      }

      Repatch.patch(Bonfire.Mailer, :send_now, [mode: :shared], fn _mail, _to ->
        {:error, {:partial_failure, [:no_credentials]}}
      end)

      conn =
        conn()
        |> get("/signup?invite=#{invite.id}")
        |> post("/signup", account_attrs)

      doc = floki_response(conn)

      # The account exists, but the person is accurately told that delivery failed.
      assert [] = Floki.find(doc, "#signup_success")
      assert [_notice] = Floki.find(doc, "[data-role='confirmation_email_failed']")
      assert [link] = Floki.find(doc, "[data-role='request_confirmation_link']")
      assert Floki.attribute(link, "href") == ["/signup/email/confirm"]

      # ...but the account was committed anyway, with no user/profile attached,
      # which is why an admin looking at the instance's people sees nothing
      assert %{id: account_id} = Bonfire.Me.Accounts.get_by_email(email)
      assert [] = Bonfire.Me.Users.by_account(account_id)

      # A later attempt recovers through confirmation rather than claiming the
      # email is merely taken: it shows the same page as a fresh signup, and the
      # confirmation mail goes out again.
      Repatch.restore(Bonfire.Mailer, :send_now, 2, mode: :shared)
      flush_emails()

      conn =
        conn()
        |> get("/signup?invite=#{invite.id}")
        |> post("/signup", account_attrs)

      doc = floki_response(conn)
      assert [_success] = Floki.find(doc, "#signup_success")
      assert [] = Floki.find(doc, "[data-role='email_confirmation_required']")
      refute Floki.text(doc) =~ "has already been taken"
      assert_confirmation_mail_sent(email)
    end

    test "can simulate SSO signup with invite", %{invite: invite} do
      invite_id = invite.id
      email = email()

      # First, visit signup with invite to store it in session (like SSO would do)
      conn = conn()
      conn = get(conn, "/signup?invite=#{invite_id}")
      assert get_session(conn, :invite) == invite_id

      # Then simulate what SSO controller would do
      assert {:ok, _account} =
               Bonfire.UI.Me.SignupController.attempt_signup(
                 conn,
                 %{openid_email: email},
                 %{},
                 must_confirm?: false
               )

      # Verify invite was redeemed
      {:ok, updated_invite} = Bonfire.Invite.Links.get(invite_id)
      # was 3, now 2
      assert updated_invite.max_uses == 2
    end
  end

  # the form carries the target on, so the confirmation email's link leads there, opened on whatever device
  test "the sign-up page puts a saved go target in its form" do
    doc = conn(go: "/somewhere/saved") |> get("/signup") |> floki_response()

    assert Floki.attribute(doc, "input[name=go]", "value") |> Enum.member?("/somewhere/saved")
  end
end
