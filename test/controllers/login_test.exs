defmodule Bonfire.UI.Me.LoginController.Test do
  use Bonfire.UI.Me.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"
  import Swoosh.TestAssertions
  alias Bonfire.Me.Accounts

  @external_host "https://blog.example.com"
  @external_url "#{@external_host}/my-article/"

  test "form renders" do
    conn = conn()
    conn = get(conn, "/login")
    doc = floki_response(conn)
    assert [form] = Floki.find(doc, "#login-form")
    refute [] == Floki.find(form, "input[type='text']")
    assert [_] = Floki.find(form, "input[type='password']")
    assert [_] = Floki.find(form, "button[type='submit']")
    assert [] = Floki.find(doc, "#dock-login-action")
  end

  # a link to the page can fill in the username (as remote interaction does for an account here), so it is anyone's to write
  for passwordless? <- [false, true] do
    describe "a username in the page's address (passwordless: #{passwordless?})" do
      setup do
        Process.put([:bonfire_ui_me, :login, :passwordless_only], unquote(passwordless?))
        :ok
      end

      test "is filled in as text, never as markup" do
        hostile = ~s("><script>alert\(1\)</script>)
        conn = get(conn(), "/login?" <> URI.encode_query(email_or_username: hostile))

        refute html_response(conn, 200) =~ "<script>alert(1)"

        assert conn
               |> floki_response()
               |> Floki.attribute("input[name='login_fields[email_or_username]']", "value") ==
                 [hostile]
      end

      test "is ignored when it isn't text, and so is where to go next" do
        conn = get(conn(), "/login?email_or_username[x]=alice&go[x]=/about")
        assert [form] = conn |> floki_response() |> Floki.find("#login-form")

        assert Floki.attribute(form, "input[name='login_fields[email_or_username]']", "value")
               |> Enum.join() == ""

        assert Floki.attribute(form, "input[name=go]", "value") |> Enum.join() == ""
      end
    end
  end

  describe "SSO-first (a trusted sign-in service, no allowed domains)" do
    setup do
      Process.put([:bonfire_open_id, :oauth2_providers],
        github: [display_name: "GitHub", redirect_uri: "/openid/client/github"]
      )

      Process.put([:bonfire_me, Accounts, :trusted_signup_providers], [:github])
      :ok
    end

    test "shows the sign-in service and folds the email login behind \"Use email instead\"" do
      doc = get(conn(), "/login") |> floki_response()

      assert Floki.text(doc) =~ "Sign in with GitHub"
      assert [folded] = Floki.find(doc, "details[data-role=email_login]")
      assert Floki.text(folded) =~ "Use email instead"
      # still there, just folded: the escape hatch if the sign-in service is down
      assert [_] = Floki.find(folded, "#login-form")
    end

    test "with allowed email domains too, the email login stays up front" do
      Process.put([:bonfire_me, Accounts, :allowed_email_domains], ["example.com"])

      doc = get(conn(), "/login") |> floki_response()

      assert [] = Floki.find(doc, "details[data-role=email_login]")
      assert [_] = Floki.find(doc, "#login-form")
    end
  end

  test "trusting a sign-in service hides the guest sign-up button" do
    # an existing account, so the instance isn't waiting for its first signup
    fake_account!()

    # by href: the guest buttons (sidebar and mobile dock) render without their `id`s
    conn()
    |> visit("/about")
    |> assert_has("a[href='/login']")
    |> assert_has("a[href='/signup']")

    Process.put([:bonfire_me, Bonfire.Me.Accounts, :trusted_signup_providers], [:github])

    conn()
    |> visit("/about")
    |> assert_has("a[href='/login']")
    |> refute_has("a[href='/signup']")
  end

  describe "passwordless_only? mode" do
    setup do
      Process.put([:bonfire_ui_me, :login, :passwordless_only], true)
      :ok
    end

    test "renders the magic-link form with the password field folded away, and no signup" do
      conn = get(conn(), "/login")
      doc = floki_response(conn)

      assert [form] = Floki.find(doc, "#login-form")
      assert [_] = Floki.find(form, "input[name='login_fields[email_or_username]']")
      assert Floki.text(form) =~ ~r/Send sign-in link/
      # the only password field is inside the collapsed "I have a password" disclosure
      assert [_] = Floki.find(form, "input[type='password']")
      assert [_] = Floki.find(form, "details[data-role=password_login] input[type='password']")
      # Signup prompt should NOT be visible in passwordless-only mode.
      refute Floki.text(doc) =~ ~r/Don't have an account/
    end

    test "\"I have a password\" reveals a password field in the same form, with its own button" do
      doc = get(conn(), "/login") |> floki_response()

      assert [form] = Floki.find(doc, "#login-form")
      assert [disclosure] = Floki.find(form, "details[data-role=password_login]")
      assert Floki.text(disclosure) =~ "I have a password"
      assert [_] = Floki.find(disclosure, "input[type='password']")
      assert [_] = Floki.find(disclosure, "button[name=login_with][value=password]")
    end

    defp login_with_password(email_or_username, password) do
      post(conn(), "/login/email", %{
        "login_fields" => %{"email_or_username" => email_or_username, "password" => password},
        "login_with" => "password"
      })
    end

    test "an account with a password can still log in with it" do
      account = fake_account!()
      _user = fake_user!(account)
      {:ok, account} = Accounts.confirm_email(account)

      conn = login_with_password(account.email.email_address, account.credential.password)

      assert redirected_to(conn, 303) == "/"
    end

    test "a wrong password shows the error with the password field open and the email kept" do
      account = fake_account!()
      {:ok, account} = Accounts.confirm_email(account)

      doc =
        login_with_password(account.email.email_address, "not-the-password")
        |> floki_response()

      assert [form] = Floki.find(doc, "#login-form")
      assert Floki.text(form) =~ "Account not found"
      assert [_] = Floki.find(form, "details[data-role=password_login][open]")

      assert Floki.attribute(form, "input[name='login_fields[email_or_username]']", "value") == [
               account.email.email_address
             ]
    end

    test "the sign-in field takes an email or a username (the browser doesn't demand an email)" do
      doc = get(conn(), "/login") |> floki_response()

      assert [form] = Floki.find(doc, "#login-form")
      assert [input] = Floki.find(form, "input[name='login_fields[email_or_username]']")
      assert Floki.attribute(input, "type") == ["text"]
      assert Floki.text(form) =~ "Email or username"
    end

    test "pressing Enter in the password field logs in with the password instead of sending a link" do
      account = fake_account!()
      _user = fake_user!(account)
      {:ok, account} = Accounts.confirm_email(account)

      # Enter submits with the form's first submit button, the hidden `login_with=enter` one
      conn =
        post(conn(), "/login/email", %{
          "login_fields" => %{
            "email_or_username" => account.email.email_address,
            "password" => account.credential.password
          },
          "login_with" => "enter"
        })

      assert redirected_to(conn, 303) == "/"
    end

    test "pressing Enter with the password left empty sends a link" do
      account = fake_account!()
      fake_user!(account)

      resp =
        post(conn(), "/login/email", %{
          "login_fields" => %{
            "email_or_username" => account.email.email_address,
            "password" => ""
          },
          "login_with" => "enter"
        })

      assert resp.resp_body =~ "Check your inbox"
      address = account.email.email_address
      assert_receive {:email, %{to: [{_, ^address}]}}, 2_000
    end

    test "Enter submits with a hidden default button, so it can log in with the password while clicking \"Send sign-in link\" can't" do
      doc = get(conn(), "/login") |> floki_response()

      assert [first | _] = Floki.find(doc, "#login-form button[type=submit]")
      assert Floki.attribute(first, "name") == ["login_with"]
      assert Floki.attribute(first, "value") == ["enter"]
    end

    test "\"Send sign-in link\" emails a link even with a password filled in (eg. by a password manager)" do
      account = fake_account!()
      fake_user!(account)
      {:ok, account} = Accounts.confirm_email(account)

      resp =
        post(conn(), "/login/email", %{
          "login_fields" => %{
            "email_or_username" => account.email.email_address,
            "password" => account.credential.password
          }
        })

      assert resp.status == 200
      assert resp.resp_body =~ "Check your inbox"
      address = account.email.email_address
      assert_receive {:email, %{to: [{_, ^address}]}}, 2_000
    end

    test "an account with a password can log in with its username" do
      account = fake_account!()
      user = fake_user!(account)
      {:ok, account} = Accounts.confirm_email(account)

      conn = login_with_password(user.character.username, account.credential.password)

      assert redirected_to(conn, 303) == "/"
    end

    for username <- ["josé", "你好", "李"] do
      test "an account can log in with a non-ASCII username (#{username}), when those are enabled" do
        Process.put([:bonfire_me, Bonfire.Me.Characters, :unicode_usernames], true)
        account = fake_account!()
        # the profile name is set apart, since names have their own minimum length
        user =
          fake_user!(account, %{username: unquote(username), name: "Test #{unquote(username)}"})

        assert user.character.username == unquote(username)
        {:ok, account} = Accounts.confirm_email(account)

        conn = login_with_password(unquote(username), account.credential.password)

        assert redirected_to(conn, 303) == "/"
      end
    end

    test "looks like a login form to password managers: no \"forgot\" action, the login page's field names" do
      doc = get(conn(), "/login") |> floki_response()

      [form] = Floki.find(doc, "#login-form")
      assert Floki.attribute(form, "action") == ["/login/email"]

      assert Floki.attribute(
               form,
               "input[name='login_fields[email_or_username]']",
               "autocomplete"
             ) ==
               ["username"]

      assert Floki.attribute(form, "input[name='login_fields[password]']", "autocomplete") ==
               ["current-password"]
    end

    test "\"Send sign-in link\" from the login form emails a link" do
      account = fake_account!()
      fake_user!(account)

      resp =
        post(conn(), "/login/email", %{
          "login_fields" => %{
            "email_or_username" => account.email.email_address,
            "password" => ""
          }
        })

      assert resp.resp_body =~ "Check your inbox"
      # sent in the background
      address = account.email.email_address
      assert_receive {:email, %{to: [{_, ^address}]}}, 2_000
    end
  end

  describe "required fields" do
    test "missing both" do
      conn = conn()
      conn = post(conn, "/login", %{"login_fields" => %{}})

      # assert_raise RuntimeError, debug(floki_response(conn))
      doc = floki_response(conn)
      assert [form] = Floki.find(doc, "#login-form")
      refute [] == Floki.find(form, "input[type='text']")

      # FIXME?

      # assert [email_error] = Floki.find(form, "span.invalid-feedback[phx-feedback-for='login-form_email']")
      # assert "can't be blank" == Floki.text(email_error)
      assert [_] = Floki.find(form, "input[type='password']")

      # assert [password_error] = Floki.find(form, "span.invalid-feedback[phx-feedback-for='login-form_password']")
      # assert "can't be blank" == Floki.text(password_error)
      assert [_] = Floki.find(form, "button[type='submit']")
    end

    test "missing password" do
      conn = conn()
      email = email()

      conn =
        post(conn, "/login", %{
          "login_fields" => %{"email_or_username" => email}
        })

      doc = floki_response(conn)
      assert [form] = Floki.find(doc, "#login-form")
      assert [_] = Floki.find(form, "input[type='password']")

      # assert [password_error] = Floki.find(form, "span.invalid-feedback[phx-feedback-for='login-form_password']")
      # assert "can't be blank" == Floki.text(password_error)
      assert [_] = Floki.find(form, "button[type='submit']")
    end

    test "missing email" do
      conn = conn()
      password = password()

      conn = post(conn, "/login", %{"login_fields" => %{"password" => password}})

      doc = floki_response(conn)
      assert [form] = Floki.find(doc, "#login-form")
      refute [] == Floki.find(form, "input[type='text']")

      # assert [email_error] = Floki.find(form, "span.invalid-feedback[phx-feedback-for='login-form_email']")
      # assert "can't be blank" == Floki.text(email_error)
      assert [_] = Floki.find(form, "button[type='submit']")
    end
  end

  test "not found" do
    conn = conn()
    email = email()
    password = password()

    params = %{
      "login_fields" => %{"email_or_username" => email, "password" => password}
    }

    conn = post(conn, "/login", params)
    # assert_raise RuntimeError, debug(floki_response(conn))
    doc = floki_response(conn)
    assert [login] = Floki.find(doc, "#login")
    # assert [div] = Floki.find(doc, "div.box__warning")
    # assert [span] = Floki.find(div, "span")
    assert Floki.text(login) =~ ~r/incorrect/
    assert [_] = Floki.find(login, "#login-form")
  end

  test "not activated" do
    conn = conn()
    account = fake_account!(%{}, must_confirm?: true)

    params = %{
      "login_fields" => %{
        "email_or_username" => account.email.email_address,
        "password" => account.credential.password
      }
    }

    conn = post(conn, "/login", params)
    # debug(conn: conn)

    # assert_raise RuntimeError, debug(floki_response(conn))
    doc = floki_response(conn)
    assert [login] = Floki.find(doc, "#login-form")
    # assert [div] = Floki.find(doc, "div.box__warning")
    # assert [span] = Floki.find(div, "span")
    assert Floki.text(login) =~ ~r/click the link/
    assert [_] = Floki.find(login, "form")
  end

  describe "success" do
    test "with email for an account with 1 user identity" do
      conn = conn()
      account = fake_account!()
      _user = fake_user!(account)
      {:ok, account} = Accounts.confirm_email(account)

      params = %{
        "login_fields" => %{
          "email_or_username" => account.email.email_address,
          "password" => account.credential.password
        }
      }

      conn = post(conn, "/login", params)
      assert redirected_to(conn, 303) == "/"
    end

    test "with email for an account with multiple user identities" do
      conn = conn()
      account = fake_account!()
      _user1 = fake_user!(account)
      _user2 = fake_user!(account)
      {:ok, account} = Accounts.confirm_email(account)

      params = %{
        "login_fields" => %{
          "email_or_username" => account.email.email_address,
          "password" => account.credential.password
        }
      }

      conn = post(conn, "/login", params)
      assert redirected_to(conn, 303) == "/switch-user"
    end

    test "with username" do
      conn = conn()
      account = fake_account!()
      user = fake_user!(account)
      {:ok, account} = Accounts.confirm_email(account)

      params = %{
        "login_fields" => %{
          "email_or_username" => user.character.username,
          "password" => account.credential.password
        }
      }

      conn = post(conn, "/login", params)
      assert redirected_to(conn, 303) == "/"
    end
  end

  describe "already signed in, visiting the embed Sign in link (/remote_interaction?...&url=)" do
    setup do
      account = fake_account!()
      user = fake_user!(account)
      {:ok, account} = Accounts.confirm_email(account)
      System.put_env("IFRAME_ALLOWED_ORIGINS", @external_host)
      on_exit(fn -> System.delete_env("IFRAME_ALLOWED_ORIGINS") end)
      {:ok, account: account, user: user}
    end

    test "honors the `url` return-to (local path) instead of dumping to the dashboard", %{
      account: account,
      user: user
    } do
      conn = conn(user: user, account: account)

      conn =
        get(conn, "/remote_interaction?" <> URI.encode_query(type: "reply", url: "/thread/abc"))

      assert redirected_to(conn) == "/thread/abc"
    end

    test "returns to an allowed embed origin with a bonfire_embed_token (so they can comment)", %{
      account: account,
      user: user
    } do
      conn = conn(user: user, account: account)

      conn =
        get(conn, "/remote_interaction?" <> URI.encode_query(type: "reply", url: @external_url))

      redirect = redirected_to(conn)
      assert redirect =~ @external_url
      assert redirect =~ "bonfire_embed_token="
    end

    test "drops a malicious external `url` (not an allowed origin) instead of open-redirecting",
         %{
           account: account,
           user: user
         } do
      conn = conn(user: user, account: account)

      conn =
        get(
          conn,
          "/remote_interaction?" <>
            URI.encode_query(type: "reply", url: "https://evil.example/steal")
        )

      redirect = redirected_to(conn)
      refute redirect =~ "evil.example"
      assert redirect == "/"
    end
  end

  describe "embed token on redirect" do
    # see also Bonfire.UI.Social.CommentsEmbedTokenTest

    setup do
      account = fake_account!()
      user = fake_user!(account)
      {:ok, account} = Accounts.confirm_email(account)
      System.put_env("IFRAME_ALLOWED_ORIGINS", @external_host)
      on_exit(fn -> System.delete_env("IFRAME_ALLOWED_ORIGINS") end)
      {:ok, account: account, user: user}
    end

    defp login_params(user, account, extra \\ %{}) do
      Map.merge(extra, %{
        "login_fields" => %{
          "email_or_username" => user.character.username,
          "password" => account.credential.password
        }
      })
    end

    test "redirect includes bonfire_embed_token when go is an allowed external origin", %{
      account: account,
      user: user
    } do
      conn = conn(go: @external_url)

      conn = post(conn, "/login", login_params(user, account))

      redirect = forwarded_to(conn)
      assert redirect =~ @external_url
      assert redirect =~ "bonfire_embed_token="
    end

    test "redirect includes bonfire_embed_token when IFRAME_ALLOWED_ORIGINS is a bare hostname",
         %{account: account, user: user} do
      System.put_env("IFRAME_ALLOWED_ORIGINS", "blog.example.com")

      conn = conn(go: @external_url)

      conn = post(conn, "/login", login_params(user, account))

      redirect = forwarded_to(conn)
      assert redirect =~ @external_url
      assert redirect =~ "bonfire_embed_token="
    end

    test "redirect includes token when go comes as form param", %{account: account, user: user} do
      conn = post(conn(), "/login", login_params(user, account, %{"go" => @external_url}))

      redirect = forwarded_to(conn)
      assert redirect =~ @external_url
      assert redirect =~ "bonfire_embed_token="
    end

    test "redirect does NOT include bonfire_embed_token when go is an internal path", %{
      account: account,
      user: user
    } do
      conn = conn(go: "/feed")

      conn = post(conn, "/login", login_params(user, account))
      refute redirected_to(conn, 303) =~ "bonfire_embed_token="
    end

    test "redirect drops external go and falls back to default when origin is not allowed", %{
      account: account,
      user: user
    } do
      System.put_env("IFRAME_ALLOWED_ORIGINS", "https://other.example.com")

      conn = conn(go: @external_url)

      conn = post(conn, "/login", login_params(user, account))

      redirect = redirected_to(conn, 303)
      assert redirect == "/"
      refute redirect =~ @external_host
      refute redirect =~ "bonfire_embed_token="
    end

    test "redirect drops a malicious external go when no origins are allowed", %{
      account: account,
      user: user
    } do
      System.delete_env("IFRAME_ALLOWED_ORIGINS")

      conn = conn(go: "https://evil.example/steal")

      conn = post(conn, "/login", login_params(user, account))

      redirect = redirected_to(conn, 303)
      assert redirect == "/"
      refute redirect =~ "evil.example"
    end
  end

  # the form carries the target on, so a sign-in link emailed from it still leads there when opened on another device, which has no cookie
  test "the sign-in page puts a saved go target in its form" do
    html = conn(go: "/somewhere/saved") |> get("/login") |> html_response(200)

    assert Floki.attribute(Floki.parse_document!(html), "input[name=go]", "value")
           |> Enum.member?("/somewhere/saved")
  end

  # eg. after a password reset: signed in to the account, no profile chosen yet. "Sign in" must lead to picking a profile, not back to the page it was clicked on.
  test "an account signed in without a profile is sent to pick one, keeping go" do
    account = fake_account!()
    _user = fake_user!(account)

    conn = get(conn(account: account), "/login?go=/about")

    assert redirected_to(conn) =~ "/switch-user"
    assert go_target(conn) == "/about"
  end

  test "an account signed in without a profile goes straight to a saved account page" do
    account = fake_account!()
    _user = fake_user!(account)

    conn = get(conn(account: account, go: "/account/password/change"), "/login")

    assert redirected_to(conn) =~ "/account/password/change"
  end
end
