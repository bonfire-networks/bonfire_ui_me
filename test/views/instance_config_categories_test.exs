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
    media: [
      # remote media, the page's own row
      :preset,
      # upload limits and image sizes, sections on the page
      :max_image_serving_size,
      :image_upload_ratio,
      :keep_image_metadata_except_location,
      :strip_author_metadata,
      :max_upload_size,
      :max_user_video_file_size,
      :max_image_megapixels,
      :max_image_aspect_ratio,
      # how many times its pixels a post image's `max` may have to be reused as the default file
      :max_reuse_pixel_factor,
      # post images, banner and video thumbnail (width and height each), avatar and instance icon, emoji
      :max_width,
      :max_height,
      :width,
      :height,
      :width,
      :height,
      :size,
      :size,
      :max_size
    ],
    interface: [:disable_feeds_customization, :disable_collapsible, :pagination_hard_max_limit]
  }

  setup do
    account = fake_account!()
    {:ok, account: account}
  end

  # the rows the category's page draws: its own and those of the sections on it, each with a control (a key whose type has no widget, eg. a map, gets no row)
  defp keys_in(category) do
    # with no viewer an instance category lists no rows, so ask as one who may edit them all
    ConfigSettingsRegistry.in_page(category, :instance, skip_boundary_check: true)
    |> page_rows()
    |> Enum.filter(fn {_keys, declaration, _access} ->
      DeclaredSettingLive.widget(declaration[:type]) != nil
    end)
    |> Enum.map(fn {keys, _declaration, _access} -> keys end)
  end

  defp page_rows(%{} = page),
    do: (page[:rows] || []) ++ Enum.flat_map(page[:sections] || [], &page_rows/1)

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

    test "sees the value the env set on a Files & media row, and the saved instance setting over it",
         %{account: account} do
      keys = [:bonfire_files, :max_upload_size]

      # the save below is mirrored into the global Application env, so it is put back afterwards
      restore_on_exit(keys, :bonfire_files)

      # stands for `UPLOAD_LIMIT` written into Config at boot (`put_env_defaults/0`), for this process tree only
      Process.put(keys, 37)
      conn = conn(user: fake_admin!(account), account: account)

      conn
      |> visit("/settings/instance/media")
      |> wait_async()
      |> assert_has(row(keys_ending(:media, :max_upload_size)) <> " input[value='37']")

      assert {:ok, _} =
               Bonfire.Common.Settings.put(keys, 52, scope: :instance, skip_boundary_check: true)

      # a process override is read before any stored setting, so the stand-in is dropped to show what the save left
      Process.delete(keys)

      conn
      |> visit("/settings/instance/media")
      |> wait_async()
      |> assert_has(row(keys_ending(:media, :max_upload_size)) <> " input[value='52']")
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
        live(
          conn(user: fake_admin!(account), account: account),
          "/settings/instance/registration"
        )

      view
      |> element(row(keys))
      |> render_change(
        keys
        |> Bonfire.Common.Settings.LiveHandler.input_name()
        |> Enum.join()
        |> Kernel.<>("=9")
        |> Plug.Conn.Query.decode()
      )

      # a stored "9" never fires the cap ("9" <= n is false in term order)
      assert Bonfire.Common.Config.get([Bonfire.Me.Users, :max_per_account], nil) === 9
    end
  end

  # saves `value` into the `last` row of `category`'s generated page, as an admin of `account`
  defp save_number(account, category, last, value) do
    keys = keys_ending(category, last)

    {:ok, view, _html} =
      live(conn(user: fake_admin!(account), account: account), "/settings/instance/#{category}")

    view
    |> element(row(keys))
    |> render_change(
      keys
      |> Bonfire.Common.Settings.LiveHandler.input_name()
      |> Enum.join()
      |> Kernel.<>("=#{value}")
      |> Plug.Conn.Query.decode()
    )
  end

  # instance settings are mirrored into the global Application env, which the sandbox doesn't roll back
  defp restore_on_exit(keys, otp_app) do
    before = Bonfire.Common.Config.get(keys, nil)

    # `delete/2` and `put/3` take the keys below the app, so an app-first path would target a nested key that does not exist
    path =
      case keys do
        [^otp_app | rest] when rest != [] -> rest
        _ -> keys
      end

    on_exit(fn ->
      if is_nil(before),
        do: Bonfire.Common.Config.delete(path, otp_app),
        else: Bonfire.Common.Config.put(path, before, otp_app)
    end)

    before
  end

  describe "limits refuse 0" do
    for {category, last, module, otp_app, value} <- [
          {:posting, :max_uploads, Bonfire.UI.Common.SmartInputLive, :bonfire_ui_common, 0},
          {:registration, :max_per_account, Bonfire.Me.Users, :bonfire_me, 0},
          {:posting, :max_uploads, Bonfire.UI.Common.SmartInputLive, :bonfire_ui_common, -1}
        ] do
      test "an admin saving #{value} for #{last} on the #{category} page is refused", %{
        account: account
      } do
        # 0 uploads raises in the composer's allow_upload, 0 profiles blocks every sign-up
        keys = [unquote(module), unquote(last)]
        before = restore_on_exit(keys, unquote(otp_app))

        save_number(account, unquote(category), unquote(last), unquote(value))

        assert Bonfire.Common.Config.get(keys, nil) == before
      end
    end
  end

  describe "scope switcher only offers scopes with rows" do
    test "the Registration page offers no link to its User scope", %{account: account} do
      # every Registration row is `scopes: [:instance]`, so the User page would be empty
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/registration")
      |> assert_path("/settings/instance/registration")
      |> refute_has("a[href='/settings/user/registration']")
    end

    test "the User scope of Registration shows an empty state, not a bare description", %{
      account: account
    } do
      conn(user: fake_user!(account), account: account)
      |> visit("/settings/user/registration")
      |> refute_has("[data-role=generated_settings] form[data-scope]")
      |> assert_has("[data-role=generated_settings] [data-role=empty_settings]")
    end
  end

  describe "max_per_account is stored as a number the cap can compare" do
    test "the saved 9 refuses a profile once the account holds 9", %{account: account} do
      # a stored "9" would pass the save assertion while the cap never fires
      restore_on_exit([Bonfire.Me.Users, :max_per_account], :bonfire_me)

      save_number(account, :registration, :max_per_account, 9)

      assert Bonfire.Common.Config.get([Bonfire.Me.Users, :max_per_account], nil) === 9

      # the admin from `save_number` is already one of the account's users
      existing = length(Bonfire.Me.Users.ids_by_account(account))
      for _ <- 1..(8 - existing)//1, do: fake_user!(account)

      assert length(Bonfire.Me.Users.check_max_per_account!(account)) == 8

      fake_user!(account)

      assert catch_throw(Bonfire.Me.Users.check_max_per_account!(account)) =~
               "maximum number of user profiles"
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

  describe "the reuse factor of post images" do
    # the upload is resized by an image tool, and its stored sizes read by one
    @describetag :image_tool
    test "an admin sees it in the image sizes group of the media page, and setting it to 1 makes a 600 by 800 post image two files",
         %{account: account} do
      keys = [:bonfire_files, :max_reuse_pixel_factor]
      row_keys = Bonfire.Common.Config.keys_tree(keys)
      restore_on_exit(keys, :bonfire_files)

      admin = fake_admin!(account)
      on_exit(fn -> File.rm_rf!("data/uploads/#{admin.id}") end)
      conn = conn(user: admin, account: account)

      conn
      |> visit("/settings/instance/media")
      |> wait_async()
      |> assert_has(row(row_keys) <> " input[type=number][step=any][min='1']")

      {:ok, view, _html} = live(conn, "/settings/instance/media")

      view
      |> element(row(row_keys))
      |> render_change(
        row_keys
        |> Bonfire.Common.Settings.LiveHandler.input_name()
        |> Enum.join()
        |> Kernel.<>("=1")
        |> Plug.Conn.Query.decode()
      )

      assert Bonfire.Common.Config.get(keys, nil) == 1.0

      # the upload reads the factor with `Config.get`: primed for this process only
      Process.put(keys, 1.0)

      # the 600 by 800 fixture
      path = Bonfire.Files.Simulation.image_file().path

      assert {:ok, _} =
               Bonfire.Files.upload(Bonfire.Files.ImageUploader, admin, %{
                 path: path,
                 filename: "pic.png"
               })

      assert [_, _] =
               Path.wildcard("data/uploads/#{admin.id}/**/*") |> Enum.filter(&File.regular?/1)
    end
  end

  describe "the auth background upload hints" do
    test "the branding page says the limit of the auth uploaders (0.5 MB), not the old image limit",
         %{account: account} do
      # the branding image upload is only on the page with the two panels layout
      [otp_app | _] = tree = Bonfire.Common.Config.keys_tree([:ui, :auth, :layout])
      restore_on_exit(tree, otp_app)

      assert {:ok, _} =
               Bonfire.Common.Settings.put([:ui, :auth, :layout], :two_panels,
                 scope: :instance,
                 skip_boundary_check: true
               )

      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/branding")
      |> assert_has("[data-id=upload_auth_background]", text: "PNG up to 0.5 MB")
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
