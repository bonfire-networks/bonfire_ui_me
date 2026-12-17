defmodule Bonfire.UI.Me.InstanceConfigCategoriesTest do
  @moduledoc "The instance Configuration rows declared at their read sites and shown on generated category pages."
  # not async: a save mirrors the instance setting into the global Application env
  use Bonfire.UI.Me.ConnCase, async: false
  @moduletag :ui

  alias Bonfire.Common.ConfigSettingsRegistry
  alias Bonfire.UI.Common.DeclaredSettingLive

  # each category's rows, by their last key
  @categories %{
    restricted_content: [:modularity, :title, :message, :cta_label, :cta_url],
    registration: [
      :allowed_email_domains,
      :invite_only,
      :max_per_account,
      :passwordless_only,
      :public_count,
      :show_moderators_to,
      :show_to
    ],
    posting: [:max_length, :max_uploads],
    media: [
      # remote media, the page's own rows: the preset, and its values (the knobs block)
      :preset,
      :values,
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
    interface: [
      :disable_feeds_customization,
      :pagination_hard_max_limit,
      :section_divider,
      :show_forms
    ]
  }

  setup do
    account = fake_account!()
    {:ok, account: account}
  end

  # the rows the category's page draws: its own and those of the sections on it, each with a control, or its value where its type has none (eg. a map)
  defp keys_in(category) do
    # with no viewer an instance category lists no rows, so ask as one who may edit them all
    ConfigSettingsRegistry.in_page(category, :instance, skip_boundary_check: true)
    |> page_rows()
    |> Enum.filter(fn {_keys, declaration, _access} ->
      DeclaredSettingLive.row_widget(declaration) != nil
    end)
    |> Enum.map(fn {keys, _declaration, _access} -> keys end)
  end

  defp page_rows(%{} = page),
    do: (page[:rows] || []) ++ Enum.flat_map(page[:sections] || [], &page_rows/1)

  defp keys_ending(category, last), do: Enum.find(keys_in(category), &(List.last(&1) == last))

  # a form, or for a list the div around its own add and remove forms
  defp row(keys), do: "[data-scope='#{DeclaredSettingLive.dom_id(keys)}']"

  describe "the registry" do
    for {category, lasts} <- @categories do
      test "lists the #{category} rows" do
        assert unquote(category) |> keys_in() |> Enum.map(&List.last/1) |> Enum.sort() ==
                 Enum.sort(unquote(lasts))
      end
    end
  end

  describe "an admin" do
    # a text row saves with its own button
    test "saves the restricted content screen's title from its generated page", %{
      account: account
    } do
      keys = keys_ending(:restricted_content, :title)
      restore_instance_on_exit([Bonfire.UI.Social.RestrictedContentLive, :title])

      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/restricted_content")
      |> within(row(keys), fn session ->
        session
        |> fill_in("Title", with: "Members only")
        |> click_button("Save")
      end)

      assert Bonfire.Social.RestrictedContent.setting(:title, nil) == "Members only"
    end

    # the sidebar links to each category, so the tab doesn't repeat them
    test "gets a link to each category from the sidebar", %{account: account} do
      session =
        conn(user: fake_admin!(account), account: account)
        |> visit("/settings/instance/configuration")
        |> assert_has("[data-role=instance_config]")

      for category <- Map.keys(@categories) do
        session
        |> assert_has("a[href='/settings/instance/#{category}']")
        |> refute_has("[data-role=instance_config] a[href='/settings/instance/#{category}']")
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

    # the keys end in `:values` under a `Calm` module, so the row is that module's knobs block (`DeclaredSettingLive.widget/2`), not the value of a map
    test "sees remote media's values on the media page as a knob per entry", %{account: account} do
      keys = keys_ending(:media, :values)
      assert keys, "control: the values are a row of the media page"
      [knob | _] = Bonfire.Files.RemoteMediaPresets.knobs()

      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/media")
      |> assert_has("form" <> row(keys))
      |> assert_has(row(keys) <> " [name='#{Enum.at(keys, -2)}[values][#{knob}]']")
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

  describe "the About tab's settings, on the Identity page" do
    @feedback Bonfire.UI.Common.WidgetFeedbackLive
    @about_keys [
      [:ui, :theme, :instance_welcome, :title],
      [:ui, :theme, :instance_welcome, :invite_contact_email],
      [@feedback, :title],
      [@feedback, :text],
      [@feedback, :cta_label],
      [@feedback, :url],
      [@feedback, :context_id],
      [@feedback, :template],
      [Bonfire.Social.Feeds, :widget_origin],
      [Bonfire.Web.Views.AboutLive, :include, :preferences]
    ]

    # instance settings are mirrored into the global Application env, which the sandbox doesn't roll back
    defp restore_instance_on_exit(keys) do
      [otp_app | keys] = Bonfire.Common.Config.keys_tree(keys)
      before = Bonfire.Common.Config.__get__(keys, nil, otp_app)

      on_exit(fn ->
        if is_nil(before),
          do: Bonfire.Common.Config.delete(keys, otp_app),
          else: Bonfire.Common.Config.put(keys, before, otp_app)
      end)
    end

    defp about_row(keys), do: keys |> Bonfire.Common.Config.keys_tree() |> row()

    test "are rows of the Identity page" do
      identity = keys_in(:identity)

      for keys <- @about_keys do
        assert Bonfire.Common.Config.keys_tree(keys) in identity, "#{inspect(keys)} has no row"
      end
    end

    test "the feedback rows are a Feedback section of the page", %{account: account} do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/identity")
      |> assert_has("section#feedback", text: "Form address")
      |> refute_has("section#feedback", text: "Welcome title")
    end

    # the widget's own fallback, so an empty row shows what visitors get
    test "an empty feedback title shows the widget's fallback as its placeholder", %{
      account: account
    } do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/identity")
      |> assert_has(about_row([@feedback, :title]) <> " input[placeholder='Feedback']")
    end

    test "an admin saves the welcome title, a text", %{account: account} do
      keys = [:ui, :theme, :instance_welcome, :title]
      restore_instance_on_exit(keys)

      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/identity")
      |> within(about_row(keys), fn session ->
        session
        |> fill_in("Welcome title", with: "Start here")
        |> click_button("Save")
      end)

      assert Bonfire.Common.Settings.get(keys, nil, :instance) == "Start here"
    end

    test "an admin saves the feedback form address, and an unsafe one is refused", %{
      account: account
    } do
      keys = [@feedback, :url]
      restore_instance_on_exit(keys)

      session =
        conn(user: fake_admin!(account), account: account)
        |> visit("/settings/instance/identity")
        |> within(about_row(keys), fn session ->
          session
          |> fill_in("Form address", with: "https://forms.example.local/wishes")
          |> click_button("Save")
        end)

      assert Bonfire.Common.Settings.get(keys, nil, :instance) ==
               "https://forms.example.local/wishes"

      session
      |> within(about_row(keys), fn session ->
        session
        |> fill_in("Form address", with: "javascript:alert(1)")
        |> click_button("Save")
      end)

      assert Bonfire.Common.Settings.get(keys, nil, :instance) ==
               "https://forms.example.local/wishes"
    end

    # options worked out for the viewer: with no group or topic, only the choice of none
    test "the feedback group or topic is a select of the viewer's options", %{account: account} do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/identity")
      |> assert_has(about_row([@feedback, :context_id]) <> " select option", text: "None")
    end

    # radios, as an option's label is over 30 characters (`DeclaredSettingLive.enum_widget/1`)
    test "an admin saves what widgets show, an enum", %{account: account} do
      keys = [Bonfire.Social.Feeds, :widget_origin]
      restore_instance_on_exit(keys)

      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/identity")
      |> within(about_row(keys), fn session ->
        choose(session, "Only content from this instance")
      end)

      assert Bonfire.Social.Feeds.widget_origin_local?()
    end

    test "an admin turns off the instance defaults on the About page, a toggle", %{
      account: account
    } do
      keys = [Bonfire.Web.Views.AboutLive, :include, :preferences]
      restore_instance_on_exit(keys)
      assert Bonfire.Web.Components.AboutContentLive.show_defaults?()

      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/identity")
      |> within(about_row(keys), fn session ->
        # the label holds the description too
        uncheck(session, "Show the instance defaults on the About page", exact: false)
      end)

      refute Bonfire.Web.Components.AboutContentLive.show_defaults?()
    end

    test "the About tab keeps only its links", %{account: account} do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/about")
      |> assert_has("[data-role=about_settings_link][href='/settings/instance/identity']")
      |> assert_has("[data-role=homepage_widgets_link]")
      |> refute_has("[data-id=feedback_settings]")
      |> refute_has("#instance_welcome_links_editor")
    end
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
    # the gate and its "sorry" line went, the keys say `read: :edit`
    test "no longer gets the permission line on the Configuration tab", %{account: account} do
      moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))

      conn(user: moderator, account: account)
      |> visit("/settings/instance/configuration")
      |> assert_path("/settings/instance/configuration")
      |> refute_has("*", text: "You don't have permission to configure the instance")
      |> assert_has("[data-role=instance_config]")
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
      # the branding image upload is only on the page with the two panels layout, which a flavour offers by listing it (Jacobin's config)
      Process.put([:bonfire, :ui, :auth_layouts], ["minimal", "two_panels"])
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

  # hidden until there is a secrets vault, since some put env secrets in the field's value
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
