defmodule Bonfire.UI.Me.InstanceConfigCategoriesTest do
  @moduledoc "The instance Configuration rows declared at their read sites and shown on generated category pages. See `team-docs/plans/instance-config-generated-pages.md`."
  # not async: a save mirrors the instance setting into the global Application env
  use Bonfire.UI.Me.ConnCase, async: false
  @moduletag :ui

  alias Bonfire.Common.ConfigSettingsRegistry
  alias Bonfire.UI.Common.DeclaredSettingLive

  # each category's rows, by their last key, as frame decisions 1 and 6 placed them
  @categories %{
    registration: [:invite_only, :max_per_account, :public_count, :show_moderators_to, :show_to],
    posting: [:max_length, :max_uploads],
    media: [:max_user_images_file_size],
    general: [:disable_feeds_customization, :disable_collapsible, :pagination_hard_max_limit]
  }

  setup do
    account = fake_account!()
    {:ok, account: account}
  end

  defp keys_in(category) do
    # with no viewer an instance category lists no rows, so ask as one who may edit them all
    ConfigSettingsRegistry.in_category(category, :instance, skip_boundary_check: true)
    |> Enum.map(fn {keys, _declaration, _access} -> keys end)
  end

  defp keys_ending(category, last), do: Enum.find(keys_in(category), &(List.last(&1) == last))

  defp row(keys), do: "form[data-scope='#{DeclaredSettingLive.dom_id(keys)}']"

  describe "the registry" do
    for {category, lasts} <- @categories do
      test "lists the #{category} rows" do
        assert unquote(category) |> keys_in() |> Enum.map(&List.last/1) |> Enum.sort() ==
                 Enum.sort(unquote(lasts))
      end
    end
  end

  describe "an admin" do
    test "gets a link to each category from the Configuration tab", %{account: account} do
      session =
        conn(user: fake_admin!(account), account: account)
        |> visit("/settings/instance/configuration")

      for category <- Map.keys(@categories) do
        assert_has(
          session,
          "[data-role=instance_config_categories] a[href='/settings/instance/#{category}']"
        )
      end
    end

    test "sees each category's rows on its generated page", %{account: account} do
      conn = conn(user: fake_admin!(account), account: account)

      for {category, _} <- @categories, keys <- keys_in(category) do
        conn
        |> visit("/settings/instance/#{category}")
        |> assert_path("/settings/instance/#{category}")
        |> assert_has(row(keys))
      end
    end

    test "saves the maximum number of users per account from the Registration page", %{
      account: account
    } do
      # instance settings are mirrored into the global Application env, which the sandbox doesn't roll back
      on_exit(fn ->
        Bonfire.Common.Config.delete([Bonfire.Me.Users, :max_per_account], :bonfire_me)
      end)

      keys = keys_ending(:registration, :max_per_account)

      {:ok, view, _html} =
        live(conn(user: fake_admin!(account), account: account), "/settings/instance/registration")

      view
      |> element(row(keys))
      |> render_change(
        keys
        |> Bonfire.Common.Settings.LiveHandler.input_name()
        |> Enum.join()
        |> Kernel.<>("=9")
        |> Plug.Conn.Query.decode()
      )

      assert Bonfire.Common.Config.get([Bonfire.Me.Users, :max_per_account], nil) in [9, "9"]
    end
  end

  describe "an instance moderator" do
    # frame decision 3: the gate and its "sorry" line went, the keys say `read: :edit`
    test "no longer gets the permission line on the Configuration tab", %{account: account} do
      moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))

      conn(user: moderator, account: account)
      |> visit("/settings/instance/configuration")
      |> assert_path("/settings/instance/configuration")
      |> refute_has("*", text: "You don't have permission to configure the instance")
      |> assert_has("[data-role=instance_config_categories]")
    end

    test "sees the Registration rows read-only", %{account: account} do
      moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))

      conn(user: moderator, account: account)
      |> visit("/settings/instance/registration")
      |> assert_path("/settings/instance/registration")
      |> assert_has(
        row(keys_ending(:registration, :public_count)) <> " input[type=checkbox][disabled]"
      )
      |> assert_has(row(keys_ending(:registration, :show_to)))
      |> refute_has(row(keys_ending(:registration, :show_to)) <> " select")
    end
  end

  # frame decision 4: hidden until the secrets vault (secrets-vault.md, Q21 a), since some put env secrets in the field's value
  test "the Configuration tab has no Search, File storage or Telemetry input", %{account: account} do
    session =
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/configuration")

    for keys <- [
          [:bonfire_search, :instance],
          [:bonfire_search, :api_key],
          [:bonfire_files, :uploads_s3_bucket],
          [:bonfire_files, :uploads_s3_access_key_id],
          [:bonfire_files, :uploads_s3_secret_access_key],
          [:opentelemetry, :enabled],
          [:sentry, :dsn],
          [:opentelemetry, :honeycomb_api_key],
          [:opentelemetry, :lightstep_api_key]
        ] do
      name = keys |> Bonfire.Common.Settings.LiveHandler.input_name() |> Enum.join()
      refute_has(session, "[name='#{name}']")
    end
  end
end
