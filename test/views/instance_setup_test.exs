defmodule Bonfire.UI.Me.InstanceSetupTest do
  @moduledoc "Setting up a new instance (`/settings/instance/setup`): who is sent there from the dashboard, and what its one form saves."
  use Bonfire.UI.Me.ConnCase, async: false

  alias Bonfire.Common.Config
  alias Bonfire.Common.Settings
  alias Bonfire.Me.Accounts
  alias Bonfire.Me.Users

  @setup "/settings/instance/setup"
  @name [:ui, :theme, :instance_name]
  @language [Bonfire.Common.Localise.Cldr, :default_locale]
  @federation [:activity_pub, :instance, :federating]
  @started [:ui, :instance_setup, :started]
  @done [:ui, :instance_setup, :done]
  @saved [:ui, :instance_setup, :saved]

  setup do
    restore_instance_settings_on_exit([@name, @language, [:invite_only], @federation, @started, @done, @saved])

    :ok
  end

  defp admin_conn do
    account = fake_account!()
    conn(user: fake_admin!(account), account: account)
  end

  # the first account and user are only made admin outside the test env
  defp as_first(fun) do
    Process.put([:bonfire, :env], :prod)
    {:ok, account} = Accounts.signup(signup_form(), is_first_account?: true)
    result = fun.(account)
    Process.delete([:bonfire, :env])
    result
  end

  defp offered_setup?(conn), do: conn |> get("/dashboard") |> sent_to_setup?()

  defp sent_to_setup?(%{status: 302} = conn), do: redirected_to(conn) == @setup
  defp sent_to_setup?(_), do: false

  defp create_profile(conn, extra \\ %{}) do
    post(
      conn,
      "/create-user",
      Map.merge(
        %{
          "user" => %{
            "profile" => %{"summary" => summary(), "name" => name()},
            "character" => %{"username" => username()}
          },
          "extra_consent" => "true",
          "code_of_conduct_consent" => "true"
        },
        extra
      )
    )
  end

  defp spanish_admin_view do
    account = fake_account!()
    admin = fake_admin!(account)
    {:ok, _} = Settings.put(@language, "es", current_user: admin, scope: :user)

    {:ok, view, _html} = live(conn(user: admin, account: account), @setup)
    view
  end

  defp choices(changes \\ %{}) do
    Map.merge(
      %{"name" => "Oak Street", "language" => "en", "invite_only" => "true", "federation" => "false"},
      changes
    )
  end

  defp says?(view, field, sentence),
    do: has_element?(view, "[data-role=instance_setup_#{field}] [data-role=chosen]", sentence)

  # sends the event itself, for values the page doesn't offer
  defp save(view, choices),
    do: render_hook(view, "Bonfire.UI.Me.InstanceSetup:save", %{"setup" => choices})

  describe "who is sent there from the dashboard" do
    test "the founder, until they save or skip it" do
      conn = as_first(&create_profile(conn(account: &1)))

      assert redirected_to(conn) == "/"
      assert Config.get(@started) == true

      conn = get(conn, "/dashboard")
      assert redirected_to(conn) == @setup

      conn = get(conn, @setup)
      assert html_response(conn, 200)

      # opened and left
      assert offered_setup?(conn)

      Config.put(@done, true)
      refute offered_setup?(conn)
    end

    test "a founder whose first profile is an organisation, after inviting the team" do
      conn = as_first(&create_profile(conn(account: &1), %{"type" => "organisation", "label" => ""}))

      assert redirected_to(conn) == "/create-user/team"
      assert Config.get(@started) == true
      assert offered_setup?(conn)
    end

    test "a founder who was signing in to an app, after going back to it" do
      conn = as_first(&create_profile(conn(account: &1), %{"go" => "/about"}))

      assert redirected_to(conn) == "/about"
      assert offered_setup?(conn)
    end

    test "a founder whose profile wasn't made on the web, as in an app's own sign-up" do
      {account, user} =
        as_first(fn account ->
          {:ok, user} =
            Users.create(
              %{profile: %{name: name(), summary: summary()}, character: %{username: username()}},
              account
            )

          {account, user}
        end)

      assert Config.get(@started) == true
      assert offered_setup?(conn(user: user, account: account))
    end

    test "not a member who gets there before the founder" do
      Config.put(@started, true)
      account = fake_account!()

      refute offered_setup?(conn(user: fake_user!(account), account: account))
    end

    test "not an admin adding a profile to a running instance" do
      account = fake_account!()
      fake_admin!(account)

      conn = create_profile(conn(account: account))

      refute Config.get(@started)
      refute offered_setup?(conn)
    end
  end

  describe "who can use it" do
    test "a member can't open it" do
      account = fake_account!()
      conn = conn(user: fake_user!(account), account: account)

      assert conn |> get(@setup) |> redirected_to()
    end

    test "a member can't save by sending its event from another page" do
      account = fake_account!()
      {:ok, view, _html} = live(conn(user: fake_user!(account), account: account), "/settings")
      before = Config.get(@name)

      save(view, choices())

      assert Config.get(@name) == before
    end

    test "a member can't skip it for the instance" do
      account = fake_account!()
      {:ok, view, _html} = live(conn(user: fake_user!(account), account: account), "/settings")

      render_hook(view, "Bonfire.UI.Me.InstanceSetup:skip", %{})

      refute Config.get(@done)
    end
  end

  describe "the form" do
    test "starts on the instance's current choices" do
      Config.put([:invite_only], false)
      Config.put(@federation, false)
      {:ok, view, _html} = live(admin_conn(), @setup)

      assert has_element?(view, "input[name='setup[invite_only]'][value=false][checked]")
      refute has_element?(view, "input[name='setup[invite_only]'][value=true][checked]")
    end

    test "says each choice in a sentence, which follows what is picked" do
      Config.put([:invite_only], true)
      Config.put(@federation, false)
      {:ok, view, _html} = live(admin_conn(), @setup)

      assert says?(view, "invite_only", "People join with an invite.")
      assert says?(view, "federation", "It isn't connected with other communities.")
      assert says?(view, "language", "It's in English.")
      refute has_element?(view, "[data-role=before_opening]")
      # closed until asked for, and then left as the person has it
      assert has_element?(view, "details#instance_setup_invite_only:not([open])[phx-mounted*=ignore_attrs]")

      view
      |> form("#instance_setup_form", setup: %{invite_only: "false", federation: "allowlist_only", language: "es"})
      |> render_change()

      assert says?(view, "invite_only", "Anyone can join.")
      assert says?(view, "federation", "It connects only with communities you choose.")
      refute says?(view, "language", "English")
      assert has_element?(view, "[data-role=before_opening]", "agree on some rules")

      view |> form("#instance_setup_form", setup: %{federation: "true"}) |> render_change()
      assert says?(view, "federation", "It's connected with other communities.")
    end

    test "starts on the founder's own language, even where the flavour comes with a name" do
      Config.put(@name, "Open Science Network")

      assert has_element?(spanish_admin_view(), "option[value=es][selected]")
    end

    test "starts on the instance's language once its name has been saved" do
      {:ok, _} = Settings.put(@name, "Oak Street", scope: :instance, skip_boundary_check: true)

      view = spanish_admin_view()
      assert has_element?(view, "option[value=en][selected]")
      refute has_element?(view, "option[value=es][selected]")
    end

    test "saves every choice at once, then goes to the choice of widgets" do
      {:ok, view, _html} = live(admin_conn(), @setup)

      view
      |> form("#instance_setup_form",
        setup: %{name: "  Oak Street  ", language: "es", invite_only: "false", federation: "allowlist_only"}
      )
      |> render_submit()

      assert_redirect(view, "/settings/instance/setup/pages")

      # as stored, not only as mirrored in the running config
      stored = fn keys -> Settings.get(keys, nil, scope: :instance) end
      assert stored.(@name) == "Oak Street"
      assert to_string(stored.(@language)) == "es"
      assert stored.([:invite_only]) == false
      assert stored.(@federation) == :allowlist_only
      assert stored.(@done) == true
      assert stored.(@saved) == true
    end

    test "names the federation choices as the federation settings do" do
      conn = conn(user: fake_admin!())
      {:ok, setup, _} = live(conn, @setup)
      {:ok, settings, _} = live(conn, "/settings/instance/bonfire_federate_activitypub")

      for name <- ["Not now", "Yes, with everyone", "Only ones we choose"] do
        assert has_element?(setup, "[data-role=instance_setup_federation] label", name)
        assert has_element?(settings, "form[data-scope=set_federation] label", name)
      end

      refute has_element?(setup, "[data-role=instance_setup_federation] label", "Manual")
      assert has_element?(settings, "form[data-scope=set_federation] label", "Manual")
    end

    test "can turn federation on or keep it off" do
      for {choice, saved} <- [{"true", true}, {"false", false}] do
        {:ok, view, _html} = live(admin_conn(), @setup)
        save(view, choices(%{"federation" => choice}))

        assert Config.get(@federation) == saved
      end
    end

    test "with an empty name saves nothing, says so, and keeps the other choices" do
      before = Config.get(@name)
      {:ok, view, _html} = live(admin_conn(), @setup)

      save(view, choices(%{"name" => "   ", "invite_only" => "false", "language" => "es"}))

      assert has_element?(view, "#instance_setup_name[aria-invalid=true]")
      assert has_element?(view, "#instance_setup_name_error[role=alert]")
      assert has_element?(view, "input[name='setup[invite_only]'][value=false][checked]")
      assert has_element?(view, "option[value=es][selected]")
      assert Config.get(@name) == before
      refute Config.get(@done)
    end

    test "refuses a choice it doesn't offer, and ignores other settings" do
      before = Config.get(@name)
      {:ok, view, _html} = live(admin_conn(), @setup)

      for forged <- [%{"federation" => "sometimes"}, %{"language" => "xx"}, %{"invite_only" => "maybe"}] do
        save(view, choices(forged))
        assert Config.get(@name) == before
      end

      tagline = Config.get([:ui, :theme, :instance_tagline])
      save(view, choices(%{"ui" => %{"theme" => %{"instance_tagline" => "forged"}}}))

      assert Config.get(@name) == "Oak Street"
      assert Config.get([:ui, :theme, :instance_tagline]) == tagline
    end

    test "leaves the on-demand federation mode alone, which it doesn't offer" do
      Config.put(@federation, :manual)
      {:ok, view, _html} = live(admin_conn(), @setup)
      looked_up = "only when someone looks them up"
      assert says?(view, "federation", looked_up)

      # through the form, which has no federation to send as none of its choices is picked
      view |> form("#instance_setup_form", setup: %{name: "Oak Street"}) |> render_change()
      assert says?(view, "federation", looked_up)
      view |> form("#instance_setup_form", setup: %{name: "Oak Street"}) |> render_submit()

      assert Config.get(@name) == "Oak Street"
      assert Config.get(@federation) == :manual
    end

    test "can be skipped without saving the choices" do
      before = Config.get(@name)
      {:ok, view, _html} = live(admin_conn(), @setup)

      view |> element("[data-role=skip_instance_setup]") |> render_click()

      assert_redirect(view, "/")
      assert Config.get(@done) == true
      # so the dashboard's list still asks for them
      assert Config.get(@saved) != true
      assert Config.get(@name) == before
    end
  end
end
