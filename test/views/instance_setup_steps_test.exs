defmodule Bonfire.UI.Me.InstanceSetupStepsTest do
  @moduledoc "\"Set up your space\" on the dashboard: who sees it, what counts as done, and that its links lead somewhere."
  use Bonfire.UI.Me.ConnCase, async: false

  alias Bonfire.Common.Config
  alias Bonfire.Common.Settings
  alias Bonfire.UI.Me.InstanceSetupStepsLive

  @steps "#instance_setup_checklist"
  @started [:ui, :instance_setup, :started]
  @name [:ui, :theme, :instance_name]
  @accent [:ui, :theme, :accent]
  @banner [:ui, :theme, :instance_image]
  @tagline [:ui, :theme, :instance_tagline]
  @welcome [:ui, :theme, :instance_welcome, :description]
  @kept [
    @started,
    @name,
    @accent,
    @banner,
    @tagline,
    @welcome,
    [:invite_only],
    [:activity_pub, :instance, :federating],
    [Bonfire.Common.Localise.Cldr, :default_locale],
    [:ui, :instance_setup, :saved],
    [:ui, :instance_setup, :address_copied],
    [:ui, :instance_setup, :done],
    [:ui, :instance_setup, :email_works],
    [:ui, :instance_setup_steps, :manual_done]
  ]

  setup do
    restore_instance_settings_on_exit(@kept)

    Config.put(@started, true)
    # set up or skipped, or the dashboard sends the admin there
    Config.put([:ui, :instance_setup, :done], true)

    account = fake_account!()
    admin = fake_admin!(account)
    {:ok, account: account, admin: admin, conn: conn(user: admin, account: account)}
  end

  defp other_admin_conn do
    account = fake_account!()
    conn(user: fake_admin!(account), account: account)
  end

  defp open(conn) do
    {:ok, view, _html} = live(conn, "/dashboard")
    view
  end

  defp done?(view, key),
    do: has_element?(view, "#{@steps} [data-id=widget_getting_started_done_step][data-key=#{key}]")

  defp tick(view, key),
    do:
      view
      |> element("#{@steps} [data-key=#{key}] [data-id=widget_getting_started_mark_done]")
      |> render_click()

  defp save(admin, keys, value),
    do: {:ok, _} = Settings.put(keys, value, current_user: admin, scope: :instance)

  describe "who sees it" do
    test "an admin of a new instance, with the steps in order", %{conn: conn} do
      view = open(conn)
      assert has_element?(view, @steps, "Set up your space")

      keys =
        view
        |> element(@steps)
        |> render()
        |> Floki.parse_fragment!()
        |> Floki.find("[data-id=widget_getting_started_step]")
        |> Enum.flat_map(&Floki.attribute(&1, "data-key"))

      assert keys ==
               ~w(basics email welcome rules look audience search_engines second_admin invite)
    end

    test "not a member", %{conn: _} do
      account = fake_account!()
      view = open(conn(user: fake_user!(account), account: account))
      refute has_element?(view, @steps)
    end

    test "not an admin of an instance that was there before the setup page", %{conn: conn} do
      Config.put(@started, false)
      refute has_element?(open(conn), @steps)
    end
  end

  describe "a step is done" do
    test "once an admin saved something of their own", %{conn: conn, admin: admin} do
      view = open(conn)
      refute done?(view, :look)

      save(admin, @accent, "moss")
      assert conn |> open() |> done?(:look)
    end

    test "for the look, with only a banner of their own", %{conn: conn, admin: admin} do
      save(admin, @banner, "/images/oak-street.png")
      assert conn |> open() |> done?(:look)
    end

    test "for the first choices, once they are saved together, not the name alone", %{conn: conn} do
      {:ok, design, _html} = live(conn, "/settings/instance/site")

      design
      |> form("#site_studio_name_form", ui: %{theme: %{instance_name: "Oak Street"}})
      |> render_submit()

      assert Config.get(@name) == "Oak Street"
      refute conn |> open() |> done?(:basics)

      {:ok, setup, _html} = live(conn, "/settings/instance/setup")
      setup |> form("#instance_setup_form") |> render_submit()
      assert_redirect(setup, "/settings/instance/setup/pages")
      assert conn |> open() |> done?(:basics)
    end

    test "for the welcome message, once it is their own, not the text the space came with", %{conn: conn} do
      shipped = Config.get(@welcome)
      assert is_binary(shipped) and shipped != ""

      save_intro = fn theme ->
        {:ok, design, _html} = live(conn, "/settings/instance/site")
        design |> form("#site_studio_intro_form", ui: %{theme: theme}) |> render_submit()
      end

      # the welcome text goes along with the headline, with a browser's line breaks
      save_intro.(%{
        instance_tagline: "For Oak Street",
        instance_welcome: %{description: shipped <> "\r\n"}
      })

      assert Config.get(@tagline) == "For Oak Street"
      refute conn |> open() |> done?(:welcome)

      save_intro.(%{instance_welcome: %{description: "Hello, neighbours"}})
      assert conn |> open() |> done?(:welcome)
    end

    test "for every admin, when one ticks it", %{conn: conn} do
      other = open(other_admin_conn())
      conn |> open() |> tick(:audience)

      # a tick made on a list opened before that keeps it
      tick(other, :search_engines)

      view = open(conn)
      assert done?(view, :audience)
      assert done?(view, :search_engines)
    end

    test "and the focus goes to the step that is open, as the pressed button is gone", %{conn: conn} do
      view = open(conn)
      tick(view, :look)

      assert has_element?(
               view,
               "#{@steps} [data-key=look][phx-mounted*='aria-expanded=true']"
             )

      # only what was just pressed moves it, not opening the page
      refute has_element?(open(conn), "#{@steps} [phx-mounted*='aria-expanded=true']")
    end

    test "and the focus goes to the button that hides the list, after the last one", %{conn: conn} do
      Config.put([:bonfire_ui_me, InstanceSetupStepsLive, :steps], [:audience])
      on_exit(fn -> Config.delete([InstanceSetupStepsLive, :steps], :bonfire_ui_me) end)

      view = open(conn)
      tick(view, :audience)

      assert has_element?(
               view,
               "#{@steps}[data-state=celebrate] [role=status][phx-mounted*=widget_getting_started_dismiss]"
             )

      assert has_element?(view, @steps, "Your space is ready")
    end

    test "for the second admin, only with another person", %{account: account} do
      step = fn -> Enum.find(InstanceSetupStepsLive.steps(), &(&1.key == :second_admin)) end

      # a second profile of the same person
      fake_user!(account)
      refute step.().done?.(nil)

      fake_admin!(fake_account!())
      assert step.().done?.(nil)
    end

    test "for the rules, once there are any" do
      step = Enum.find(InstanceSetupStepsLive.steps(), &(&1.key == :rules))

      Repatch.patch(Bonfire.CommunityRules, :any_rules?, fn -> false end)
      refute step.done?.(nil)

      Repatch.patch(Bonfire.CommunityRules, :any_rules?, [force: true], fn -> true end)
      assert step.done?.(nil)
    end

    test "for inviting, once there is a link", %{conn: conn, admin: admin} do
      refute conn |> open() |> done?(:invite)
      {:ok, _} = Bonfire.Invite.Links.create(admin, %{max_days_valid: 28})
      assert conn |> open() |> done?(:invite)
    end

    test "for inviting, once the address is copied where anyone can join", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/settings/instance/setup/invite")
      refute conn |> open() |> done?(:invite)

      view |> element("#instance_setup_copy") |> render_click()
      assert conn |> open() |> done?(:invite)
    end
  end

  test "done steps leave the list for a row that opens, and still lead to their page", %{conn: conn} do
    view = open(conn)
    refute has_element?(view, "#{@steps} [data-id=widget_getting_started_show_done]")

    tick(view, :audience)
    tick(view, :rules)

    refute has_element?(
             view,
             "#{@steps} [data-id=widget_getting_started_step][data-key=audience]"
           )

    toggle = "#{@steps} [data-id=widget_getting_started_show_done]"
    assert has_element?(view, "#{toggle}[aria-expanded=false]", "2 done")
    assert has_element?(view, "#{@steps}_done[hidden]")
    assert has_element?(view, "#{@steps} [role=progressbar][aria-valuenow='2'][aria-valuemax='9']")

    view |> element(toggle) |> render_click()

    assert has_element?(view, "#{toggle}[aria-expanded=true]")
    refute has_element?(view, "#{@steps}_done[hidden]")

    assert has_element?(
             view,
             "#{@steps} [data-key=audience] a[href='/settings/instance/bonfire_ui_boundaries']"
           )
  end

  test "opening a step closes the one that was open", %{conn: conn} do
    view = open(conn)
    toggle = &"#{@steps} [data-key=#{&1}] [data-id=widget_getting_started_step_toggle]"
    assert has_element?(view, toggle.(:basics) <> "[aria-expanded=true]")

    view |> element(toggle.(:rules)) |> render_click()

    assert has_element?(view, toggle.(:rules) <> "[aria-expanded=true]")
    assert has_element?(view, toggle.(:basics) <> "[aria-expanded=false]")
  end

  test "hiding it hides it for that admin only", %{conn: conn} do
    other = other_admin_conn()
    view = open(conn)

    view |> element("#{@steps} [data-id=widget_getting_started_dismiss]") |> render_click()

    assert has_element?(view, "#{@steps}[data-state=hidden]")
    assert has_element?(open(conn), "#{@steps}[data-state=hidden]")
    assert has_element?(open(other), "#{@steps}[data-state=step]")
  end

  test "every step leads to a page its admin can open", %{conn: conn} do
    for %{key: key, cta_path: path} <- InstanceSetupStepsLive.steps() do
      conn = get(conn, path)
      assert conn.status == 200, "#{key} leads to #{path}, which answered #{conn.status}"
    end
  end

  test "a flavour can choose the steps and their order" do
    Process.put([:bonfire_ui_me, InstanceSetupStepsLive, :steps], [:invite, :rules, :unknown])
    assert Enum.map(InstanceSetupStepsLive.steps(), & &1.key) == [:invite, :rules]
  end
end
