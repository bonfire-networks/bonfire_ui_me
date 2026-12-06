defmodule Bonfire.UI.Me.InstanceSettingsAccessTest do
  @moduledoc "Who may open each instance settings tab (`Bonfire.UI.Me.InstanceSettings`), from the page and its nav. See `team-docs/plans/instance-settings-access.md`."
  use Bonfire.UI.Me.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"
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

  setup do
    account = fake_account!()
    {:ok, account: account}
  end

  # override one tab's access for this test's processes (config reads walk the process tree in tests)
  defp put_tab_access(tab, access) do
    tabs = Bonfire.Common.Config.get([InstanceSettings, :tabs], [], :bonfire_ui_me)
    Process.put([:bonfire_ui_me, InstanceSettings, :tabs], Keyword.put(tabs, tab, access: access))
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
      |> refute_has("fieldset[disabled]")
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

    # the user menu links here: the bare page renders the instance overview, not a page for an unknown extension
    test "opens the bare instance settings page, read-only", %{conn: conn} do
      conn
      |> visit("/settings/instance")
      |> assert_path("/settings/instance")
      |> assert_has("fieldset[disabled]")
      |> refute_has("#extension_settings")
    end

    test "gets the instance settings link in the user menu", %{conn: conn} do
      conn
      |> visit("/settings")
      |> assert_has("a[href='/settings/instance']")
    end
  end

  describe "a read verb" do
    test "gives a read-only page, and nothing to a user without it", %{account: account} do
      put_tab_access(:about, edit: :configure, read: :mediate)

      conn(user: Bonfire.Me.Fake.instance_role!(fake_user!(account), :mediate), account: account)
      |> visit("/settings/instance/about")
      |> assert_path("/settings/instance/about")
      |> assert_has("fieldset[disabled] [data-id=feedback_settings]")

      conn(user: fake_user!(account), account: account)
      |> visit("/settings/instance/about")
      |> assert_path("/error/unauthorized")
    end

    test "is editable, not read-only, for an admin", %{account: account} do
      put_tab_access(:about, edit: :configure, read: :mediate)

      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/about")
      |> assert_has("[data-id=feedback_settings]")
      |> refute_has("fieldset[disabled]")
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

  describe "InstanceSettings.access/2" do
    test "reads tabs declared by different extensions from one merged list" do
      tabs = Bonfire.Common.Config.get([InstanceSettings, :tabs], [], :bonfire_ui_me)

      # bonfire_ui_social's RuntimeConfig
      assert tabs[:blocks_import][:access] == [edit: :block, read: :mediate]
      # bonfire_ui_me's own
      assert tabs[:members][:access] == [edit: :mediate]
      # a tab only `:configure` may open has no row: it gets `default_access:`
      refute tabs[:about]
    end

    test "gives a tab nobody declared the default access, without making an atom", %{
      account: account
    } do
      tab = "no_such_tab_#{System.unique_integer([:positive])}"
      admin = fake_admin!(account)

      assert InstanceSettings.access(admin, tab) == :edit
      assert InstanceSettings.access(fake_user!(account), tab) == nil
      assert_raise ArgumentError, fn -> String.to_existing_atom(tab) end
    end

    test "an override of one field keeps the rest of the entry", %{account: account} do
      tabs = Bonfire.Common.Config.get([InstanceSettings, :tabs], [], :bonfire_ui_me)

      # how a flavour's `config :bonfire_ui_me, InstanceSettings, tabs: [...]` merges into the extensions' (`config/3`)
      merged =
        Elixir.Config.Reader.merge(
          [bonfire_ui_me: [{InstanceSettings, [tabs: tabs]}]],
          bonfire_ui_me: [{InstanceSettings, [tabs: [blocks_import: [access: [read: false]]]]}]
        )[:bonfire_ui_me][InstanceSettings][:tabs]

      assert merged[:blocks_import][:access] == [edit: :block, read: false]

      Process.put([:bonfire_ui_me, InstanceSettings, :tabs], merged)
      mediator = Bonfire.Me.Fake.instance_role!(fake_user!(account), :mediate)
      blocker = Bonfire.Me.Fake.instance_role!(fake_user!(account), :block)

      assert InstanceSettings.access(mediator, "blocks_import") == nil
      assert InstanceSettings.access(blocker, "blocks_import") == :edit
    end
  end
end
