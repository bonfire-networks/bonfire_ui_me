defmodule Bonfire.UI.Me.SettingsExtensionPageTest do
  @moduledoc "The settings page of an extension (`/settings/<scope>/<extension>`) lists every key the extension declares, with or without a `category:`, and the settings nav links to it, as does the settings search."
  # not async: the tests plant registry data in the global `:persistent_term`, and a test's restore would wipe another's plant
  use Bonfire.UI.Me.ConnCase, async: false
  @moduletag :ui

  alias Bonfire.Common.ConfigSettingsRegistry
  alias Bonfire.UI.Common.DeclaredSettingLive

  # declared by the extension `with_keys` below
  defmodule WithKeys do
    use Bonfire.Common.Config
    use Bonfire.Common.Settings
    use Bonfire.Common.Localise

    def probes do
      Settings.declare_and_get(
        [name: l("Probe flag without a category"), scopes: [:user, :instance], type: :boolean],
        [:ext_page_probe, :no_category],
        false
      )

      Settings.declare_and_get(
        [
          category: :discussions,
          name: l("Probe flag with a category"),
          scopes: [:user, :instance],
          type: :boolean
        ],
        [:ext_page_probe, :with_category],
        false
      )
    end
  end

  # declared by the extension `instance_only` below
  defmodule InstanceOnly do
    use Bonfire.Common.Config
    use Bonfire.Common.Settings
    use Bonfire.Common.Localise

    def probes do
      Settings.declare_and_get(
        [name: l("Probe instance flag"), scopes: [:instance], type: :boolean],
        [:ext_page_probe, :instance_only],
        false
      )
    end
  end

  @no_category [:ext_page_probe, :no_category]
  @with_category [:ext_page_probe, :with_category]

  setup do
    account = fake_account!()

    # three enabled extensions that declare no settings component or nav: two get planted keys, the third none
    [with_keys, instance_only, no_keys] = bare_extensions() |> Enum.take(3)

    plant(with_keys, WithKeys)
    plant(instance_only, InstanceOnly)

    {:ok, account: account, with_keys: with_keys, instance_only: instance_only, no_keys: no_keys}
  end

  defp bare_extensions do
    with_modules = Bonfire.UI.Common.SettingsModule.app_modules()

    Bonfire.Common.Extensions.loaded_deps_names()
    |> Enum.filter(fn app ->
      not Map.has_key?(with_modules, app) and
        Bonfire.Common.ExtensionModule.extension(app) != nil and
        Bonfire.Common.Extend.extension_enabled?(app) and
        ConfigSettingsRegistry.in_app(app, :user, skip_boundary_check: true) == [] and
        ConfigSettingsRegistry.in_app(app, :instance, skip_boundary_check: true) == []
    end)
  end

  # as if `module` was declared by `app`, restored after the test
  defp plant(app, module) do
    original = ConfigSettingsRegistry.cached_data()
    probe = ConfigSettingsRegistry.prepare_data_for_cache([{app, [module]}])

    planted =
      original
      |> Map.put(:stamp, probe.stamp)
      |> Map.update!(:settings, &Map.merge(&1, probe.settings))
      |> Map.update!(:declared, &%{&1 | exact: Map.merge(&1.exact, probe.declared.exact)})
      |> Map.update!(:search_docs, fn docs ->
        Map.new(docs, fn {scope, list} ->
          {scope, list ++ Enum.filter(probe.search_docs[scope], &(&1.kind == :setting))}
        end)
      end)

    :persistent_term.put(ConfigSettingsRegistry, planted)
    on_exit(fn -> :persistent_term.put(ConfigSettingsRegistry, original) end)
  end

  # the registry normalises keys with the otp_app first
  defp row_id(keys), do: keys |> Bonfire.Common.Config.keys_tree() |> DeclaredSettingLive.dom_id()

  defp row(keys), do: "form[data-scope='#{row_id(keys)}']"

  describe "at user scope" do
    test "the page lists the keys the extension declares, with or without a category", %{
      account: account,
      with_keys: app
    } do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings/user/#{app}")
      |> wait_async()
      |> assert_has(row(@no_category))
      |> assert_has(row(@with_category))
      |> refute_has("p", text: "No settings available for this extension.")
    end

    test "a key with a category is also on its category's page", %{account: account} do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings/user/discussions")
      |> wait_async()
      |> assert_has(row(@with_category))
      |> refute_has(row(@no_category))
    end

    test "an extension with no key for the scope says it has no settings", %{
      account: account,
      instance_only: app
    } do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings/user/#{app}")
      |> wait_async()
      |> assert_has("p", text: "No settings available for this extension.")
      |> refute_has(row([:ext_page_probe, :instance_only]))
    end

    test "the nav links to an extension that has a key for the scope, and no other", %{
      account: account,
      with_keys: with_keys,
      instance_only: instance_only,
      no_keys: no_keys
    } do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings")
      |> wait_async()
      |> assert_has("a[href='/settings/user/#{with_keys}']")
      |> refute_has("a[href='/settings/user/#{instance_only}']")
      |> refute_has("a[href='/settings/user/#{no_keys}']")
    end

    test "the search links a key with no category to its extension's page", %{
      account: account,
      with_keys: app
    } do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings/user/search?q=#{URI.encode_www_form("without a category")}")
      |> assert_has(
        "#settings_search_results a[href='/settings/user/#{app}?highlight=#{row_id(@no_category)}#highlighted']"
      )
    end
  end

  describe "at instance scope" do
    test "an admin's page lists the keys the extension declares", %{
      account: account,
      with_keys: app
    } do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/#{app}")
      |> wait_async()
      |> assert_has(row(@no_category))
      |> assert_has(row(@with_category))
      |> refute_has("p", text: "No settings available for this extension.")
    end

    test "the page of an extension that only has an instance key lists it", %{
      account: account,
      instance_only: app
    } do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/#{app}")
      |> wait_async()
      |> assert_has(row([:ext_page_probe, :instance_only]))
    end

    test "a plain user is refused the page", %{account: account, with_keys: app} do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings/instance/#{app}")
      |> assert_path("/error/unauthorized")
    end

    test "the nav links to each extension that has a key, and no other", %{
      account: account,
      with_keys: with_keys,
      instance_only: instance_only,
      no_keys: no_keys
    } do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/#{with_keys}")
      |> wait_async()
      |> assert_has("a[href='/settings/instance/#{with_keys}']")
      |> assert_has("a[href='/settings/instance/#{instance_only}']")
      |> refute_has("a[href='/settings/instance/#{no_keys}']")
    end

    test "the search links a key with no category to its extension's page", %{
      account: account,
      instance_only: app
    } do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/search?q=#{URI.encode_www_form("Probe instance flag")}")
      |> assert_has(
        "#settings_search_results a[href='/settings/instance/#{app}?highlight=#{row_id([:ext_page_probe, :instance_only])}#highlighted']"
      )
    end
  end
end
