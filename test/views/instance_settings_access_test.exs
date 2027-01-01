defmodule Bonfire.UI.Me.InstanceSettingsAccessTest do
  @moduledoc "Who may open each instance settings tab (`Bonfire.UI.Me.InstanceSettings`), from the page and its nav."
  # not async: some tests plant registry data in the global `:persistent_term`, and a test's restore would wipe another's plant
  use Bonfire.UI.Me.ConnCase, async: false
  @moduletag :ui

  alias Bonfire.UI.Me.InstanceSettings

  # the tabs reported open to everyone on bonfire.cafe, by their URL
  @reported_tabs [
    "about",
    "branding",
    "remote_instances",
    "extensions",
    "blocks_import",
    "boundaries/roles",
    "federation_status",
    "import_status",
    "config_settings_registry"
  ]

  # the composer, also on the page, disables its summary field while it's hidden
  @read_only_tab "fieldset[disabled]:not(#smart_input_summary)"

  setup do
    account = fake_account!()
    {:ok, account: account}
  end

  # as `declare_instance_tab(tab, access: access)` would leave the registry, restored after the test
  defp plant_tab_access(tab, access) do
    original = Bonfire.Common.ConfigSettingsRegistry.cached_data()

    planted =
      Map.update(original, :instance_tab_access, %{tab => access}, &Map.put(&1, tab, access))

    :persistent_term.put(Bonfire.Common.ConfigSettingsRegistry, planted)
    on_exit(fn -> :persistent_term.put(Bonfire.Common.ConfigSettingsRegistry, original) end)
  end

  describe "a plain user" do
    for tab <- @reported_tabs do
      test "is refused /settings/instance/#{tab}, which an admin opens", %{account: account} do
        conn(user: fake_user!(account), account: account)
        |> visit("/settings/instance/#{unquote(tab)}")
        |> assert_path("/error/unauthorized")

        admin = fake_admin!(account)

        conn(user: admin, account: account)
        |> visit("/settings/instance/#{unquote(tab)}")
        |> assert_path("/settings/instance/#{unquote(tab)}")
      end
    end

    test "gets no instance settings link in the user menu", %{account: account} do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings")
      |> refute_has("a[href='/settings/instance']")
    end

    # checked by `any_access?/1`, not as a tab
    test "is refused the bare instance settings page", %{account: account} do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings/instance")
      |> assert_path("/error/unauthorized")
    end

    test "can't open the instance settings for a tab nobody declared", %{account: account} do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings/instance/bonfire_ui_social")
      |> assert_path("/error/unauthorized")
    end
  end

  describe "a custom role holding only :block" do
    setup %{account: account} do
      user = Bonfire.Me.Fake.instance_role!(fake_user!(account), :block)
      {:ok, conn: conn(user: user, account: account)}
    end

    test "opens blocks import, declared by bonfire_ui_social, with its nav link", %{conn: conn} do
      conn
      |> visit("/settings/instance/blocks_import")
      |> assert_path("/settings/instance/blocks_import")
      |> assert_has("#import_type")
      |> assert_has("a[href='/settings/instance/blocks_import']")
      |> refute_has(@read_only_tab)
    end

    test "gets neither the about page nor its nav link", %{conn: conn} do
      conn
      |> visit("/settings/instance/blocks_import")
      |> refute_has("a[href='/settings/instance/about']")
      |> refute_has("a[href='/settings/instance/config_settings_registry']")

      conn
      |> visit("/settings/instance/about")
      |> assert_path("/error/unauthorized")

      conn
      |> visit("/settings/instance/config_settings_registry")
      |> assert_path("/error/unauthorized")
    end

    # where the user menu links
    test "opens the bare instance settings page, the intro", %{conn: conn} do
      conn
      |> visit("/settings/instance")
      |> assert_path("/settings/instance")
      |> assert_has("#instance_settings_intro")
      |> refute_has(@read_only_tab)
      |> refute_has("#extension_settings")
    end

    test "gets the instance settings link in the user menu", %{conn: conn} do
      conn
      |> visit("/settings")
      |> assert_has("a[href='/settings/instance']")
    end
  end

  describe "an instance moderator" do
    # a category with the tab's own slug would open it by the category's keys instead
    test "can act on members, not only look at them", %{account: account} do
      moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))

      conn(user: moderator, account: account)
      |> visit("/settings/instance/members")
      |> assert_path("/settings/instance/members")
      |> refute_has(@read_only_tab)
    end

    # its keys need `:configure`
    test "opens the branding tab, read-only", %{account: account} do
      # a flavour offering two layouts, so the layout select is shown
      Process.put([:bonfire, :ui, :auth_layouts], ["minimal", "two_panels"])
      moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))

      conn(user: moderator, account: account)
      |> visit("/settings/instance/branding")
      |> assert_path("/settings/instance/branding")
      |> assert_has("fieldset[disabled] #auth_layout_select")
      # a disabled fieldset doesn't stop LiveView's drop handler
      |> refute_has("fieldset [phx-drop-target]")
    end

    # most keys on the tab need `:configure`, so a moderator's save of any form there was refused; they change name, tagline, banner and icon in the Studio
    test "opens the configuration tab, read-only", %{account: account} do
      moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))

      conn(user: moderator, account: account)
      |> visit("/settings/instance/configuration")
      |> assert_path("/settings/instance/configuration")
      |> assert_has("fieldset[disabled] [data-role=instance_config]")
      |> refute_has("fieldset [phx-drop-target]")
    end

    # Name, Headline, Description, Icon and Banner let `:edit` in, so a moderator edits those rows; the rest are read-only or left out
    test "opens the identity category, its rows read-only or left out", %{account: account} do
      # a flavour offering two layouts, so the layout gets a row
      Process.put([:bonfire, :ui, :auth_layouts], ["minimal", "two_panels"])
      moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))
      row = &"form[data-scope='#{Bonfire.UI.Common.DeclaredSettingLive.dom_id(&1)}']"

      conn(user: moderator, account: account)
      |> visit("/settings/instance/identity")
      |> assert_path("/settings/instance/identity")
      # `read: :edit`
      |> assert_has(
        row.([:bonfire, :ui, :theme, :banner_as_icon]) <> " input[type=checkbox][disabled]"
      )
      |> assert_has(row.([:bonfire, :ui, :auth, :layout]))
      |> refute_has(row.([:bonfire, :ui, :auth, :layout]) <> " select")
      # `edit: {:any, [:configure, :edit]}`, as the name and headline
      |> assert_has(row.([:bonfire, :ui, :theme, :instance_description]) <> " textarea")
      |> refute_has(row.([:bonfire, :ui, :theme, :instance_description]) <> " textarea[disabled]")
      # no `access:`, so only `:configure` may read it
      |> refute_has(row.([:bonfire, :ui, :theme, :guest_corners]))
    end
  end

  # shown when any tab opens, so its target must open too
  describe "the user menu's instance settings link" do
    test "leads somewhere a role holding only :edit may open", %{account: account} do
      editor = Bonfire.Me.Fake.instance_role!(fake_user!(account), :edit)

      conn(user: editor, account: account)
      |> visit("/settings")
      |> assert_has("a[href='/settings/instance']")
      |> visit("/settings/instance")
      |> refute_path("/error/unauthorized")
    end

    test "leads somewhere a role only a category's keys grant may open", %{account: account} do
      pinner = Bonfire.Me.Fake.instance_role!(fake_user!(account), :pin)
      plant_pin_category()

      conn(user: pinner, account: account)
      |> visit("/settings")
      |> assert_has("a[href='/settings/instance']")
      |> visit("/settings/instance")
      |> refute_path("/error/unauthorized")
    end
  end

  describe "a read verb" do
    test "gives a read-only page, and nothing to a user without it", %{account: account} do
      plant_tab_access(:about, edit: :configure, read: :mediate)

      conn(user: Bonfire.Me.Fake.instance_role!(fake_user!(account), :mediate), account: account)
      |> visit("/settings/instance/about")
      |> assert_path("/settings/instance/about")
      |> assert_has("fieldset[disabled] [data-role=homepage_widgets_link]")

      conn(user: fake_user!(account), account: account)
      |> visit("/settings/instance/about")
      |> assert_path("/error/unauthorized")
    end

    test "is editable, not read-only, for an admin", %{account: account} do
      plant_tab_access(:about, edit: :configure, read: :mediate)

      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/about")
      |> assert_has("[data-role=homepage_widgets_link]")
      |> refute_has(@read_only_tab)
    end
  end

  describe "InstanceSettings.any_access?/2" do
    # a category needing only `:pin`, which no config tab grants
    defp plant_pin_category do
      original = Bonfire.Common.ConfigSettingsRegistry.cached_data()

      planted =
        original
        |> Map.update(:categories, %{}, &Map.put(&1, :access_probe_pin, name: "Pin probe"))
        |> Map.update(
          :category_access,
          %{},
          &Map.put(&1, :access_probe_pin, edit: [:pin], read: [:pin])
        )

      :persistent_term.put(Bonfire.Common.ConfigSettingsRegistry, planted)
      on_exit(fn -> :persistent_term.put(Bonfire.Common.ConfigSettingsRegistry, original) end)
    end

    test "counts a role that only a settings category's keys grant", %{account: account} do
      pinner = Bonfire.Me.Fake.instance_role!(fake_user!(account), :pin)

      # control: without the category, `:pin` opens no tab
      refute InstanceSettings.any_access?(current_user: pinner, current_account: account)

      plant_pin_category()
      assert InstanceSettings.any_access?(current_user: pinner, current_account: account)

      assert :edit ==
               InstanceSettings.access(
                 [current_user: pinner, current_account: account],
                 :access_probe_pin
               )
    end
  end

  describe "a tab declared with declare_instance_tab" do
    test "opens for its verb and is refused to a plain user", %{account: account} do
      inviter = Bonfire.Me.Fake.instance_role!(fake_user!(account), :invite)
      plain = fake_user!(account)

      # control: undeclared, the tab falls back to `:configure`
      assert nil == InstanceSettings.access(inviter, :access_probe_tab)

      plant_tab_access(:access_probe_tab, edit: :invite)
      assert :edit == InstanceSettings.access(inviter, :access_probe_tab)
      assert nil == InstanceSettings.access(plain, :access_probe_tab)
    end

    test "counts for the instance settings link", %{account: account} do
      pinner = Bonfire.Me.Fake.instance_role!(fake_user!(account), :pin)

      # control: no declaration or category grants `:pin`
      refute InstanceSettings.any_access?(current_user: pinner, current_account: account)

      plant_tab_access(:access_probe_tab, edit: :pin)
      assert InstanceSettings.any_access?(current_user: pinner, current_account: account)
    end

    test "with only a read verb, is read-only for it and editable by admins", %{account: account} do
      mediator = Bonfire.Me.Fake.instance_role!(fake_user!(account), :mediate)

      plant_tab_access(:access_probe_tab, read: :mediate)
      assert :read == InstanceSettings.access(mediator, :access_probe_tab)
      assert :edit == InstanceSettings.access(fake_admin!(fake_account!()), :access_probe_tab)
    end
  end

  describe "InstanceSettings.access/2" do
    test "gives a tab nobody declared the default access, without making an atom", %{
      account: account
    } do
      tab = "no_such_tab_#{System.unique_integer([:positive])}"
      admin = fake_admin!(account)

      assert InstanceSettings.access(admin, tab) == :edit
      assert InstanceSettings.access(fake_user!(account), tab) == nil
      assert_raise ArgumentError, fn -> String.to_existing_atom(tab) end
    end
  end
end
