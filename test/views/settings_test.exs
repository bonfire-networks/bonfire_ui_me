defmodule Bonfire.UI.Me.SettingsTest do
  use Bonfire.UI.Me.ConnCase, async: false
  use Mneme
  import Phoenix.LiveViewTest
  # alias Bonfire.Files.Simulation, as: FakeFiles

  alias Bonfire.Posts
  alias Bonfire.Social.Boosts
  alias Bonfire.Social.Likes
  alias Bonfire.Social.Graph.Follows
  alias Bonfire.Common.Config

  setup_all do
    orig1 = Config.get(:pagination_hard_max_limit)

    orig2 = Config.get(:default_pagination_limit)

    Config.put(:pagination_hard_max_limit, 10)

    Config.put(:default_pagination_limit, 10)

    on_exit(fn ->
      Config.put(:pagination_hard_max_limit, orig1)

      Config.put(:default_pagination_limit, orig2)
    end)
  end

  setup do
    account = fake_account!()
    alice = fake_user!(account)
    conn = conn(user: alice, account: account)
    {:ok, conn: conn, account: account, alice: alice}
  end

  describe "Appearance" do
    test "As a user I can revert my theme override to follow the instance theme" do
      account = fake_account!()
      alice = fake_user!(account)

      # alice overrode the instance theme with her own mode + light theme name
      assert {:ok, _} =
               Bonfire.Common.Settings.put([:ui, :theme, :preferred], :dark,
                 current_user: alice,
                 scope: :user
               )

      conn = conn(user: alice, account: account)
      next = "/settings/user/appearance"

      conn
      |> visit(next)
      |> assert_has("#theme-settings-user-dark-button[aria-pressed=true]")
      |> click_button("#theme-settings-user-follow-button", "Follow instance theme")

      # re-visit for fresh server state: her override is gone, following is the default
      conn
      |> visit(next)
      |> assert_has("#theme-settings-user-follow-button[aria-pressed=true]")
      |> refute_has("#theme-settings-user-dark-button[aria-pressed=true]")
    end

    test "As a new user I follow the instance theme by default" do
      account = fake_account!()
      alice = fake_user!(account)
      conn = conn(user: alice, account: account)

      conn
      |> visit("/settings/user/appearance")
      |> assert_has("#theme-settings-user-follow-button[aria-pressed=true]")
      |> refute_has("#theme-settings-user-system-button[aria-pressed=true]")
    end

    test "As a user I can choose the system theme, even when the instance's dark theme is a stale name" do
      # an instance configured with a dark theme that no longer exists (no CSS is compiled for it)
      original = Config.get([:ui, :theme, :instance_theme])
      Config.put([:ui, :theme, :instance_theme], "bonfire")
      on_exit(fn -> Config.put([:ui, :theme, :instance_theme], original) end)

      known_themes = Config.get([:ui, :themes_dark], []) ++ Config.get([:ui, :themes_light], [])
      refute "bonfire" in known_themes

      account = fake_account!()
      alice = fake_user!(account)

      # alice first chose a fixed light theme, so choosing system is a real change
      assert {:ok, _} =
               Bonfire.Common.Settings.put([:ui, :theme, :preferred], :light,
                 current_user: alice,
                 scope: :user
               )

      conn = conn(user: alice, account: account)
      next = "/settings/user/appearance"

      conn
      |> visit(next)
      |> assert_has("#theme-settings-user-light-button[aria-pressed=true]")
      |> click_button("#theme-settings-user-system-button", "Automatic")
      |> unwrap(fn view ->
        # the page switches to following the device, with two existing themes to switch between
        assert_push_event(view, "set_theme", %{theme: "system", light: light, dark: dark})
        assert light in known_themes
        assert dark in known_themes
        render(view)
      end)

      # re-visit for fresh server state: system is now her saved choice
      conn
      |> visit(next)
      |> assert_has("#theme-settings-user-system-button[aria-pressed=true]")
      |> refute_has("#theme-settings-user-light-button[aria-pressed=true]")

      # and the page is rendered in system mode, with two existing themes to switch between
      html = conn |> get(next) |> html_response(200)
      [root] = html |> Floki.parse_document!() |> Floki.find("html")
      assert Floki.attribute(root, "data-theme-mode") == ["system"]
      assert [light] = Floki.attribute(root, "data-theme-light")
      assert [dark] = Floki.attribute(root, "data-theme-dark")
      assert light in known_themes
      assert dark in known_themes
    end

    test "the theme mode buttons don't submit a settings form they sit in", %{conn: conn} do
      # a button without a type submits its form, and a settings form has only phx-change, so the browser would reload the page (the picker sits in one where a page wraps it, eg. the account page)
      session = visit(conn, "/settings/user/appearance")

      for mode <- ~w(follow dark light system custom) do
        assert_has(session, "#theme-settings-user-#{mode}-button[type=button]")
      end
    end

    test "A new user's pages use the system theme by default" do
      # a flavour can set another mode for its instances (eg. one with a single theme)
      original = Config.get([:ui, :theme, :preferred])
      Config.put([:ui, :theme, :preferred], nil)
      on_exit(fn -> Config.put([:ui, :theme, :preferred], original) end)

      account = fake_account!()
      alice = fake_user!(account)
      conn = conn(user: alice, account: account)

      html = conn |> get("/settings/user/appearance") |> html_response(200)
      [root] = html |> Floki.parse_document!() |> Floki.find("html")
      assert Floki.attribute(root, "data-theme-mode") == ["system"]
    end

    test "the custom editor renders every supported colour as inherited", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/settings/user/appearance")

      view
      |> element("#theme-settings-user-custom-button")
      |> render_click()

      swatches =
        view
        |> render()
        |> Floki.parse_fragment!()
        |> Floki.find("#theme-settings-user-custom-themes button:has([data-color])")

      assert length(swatches) == 20

      for swatch <- swatches do
        assert [label] = Floki.attribute(swatch, "aria-label")
        assert label =~ "Inherited"
      end

      refute has_element?(view, "[data-role=colour_changed]")
      refute has_element?(view, "[data-color-key]")

      view
      |> element("#theme-settings-user-swatch-primary")
      |> render_click()

      document =
        view
        |> render()
        |> Floki.parse_fragment!()

      [editor] = Floki.find(document, "[data-color-key=color-primary]")

      [base_theme] =
        Floki.attribute(document, "#theme-settings-user-custom-preview", "data-theme")

      assert Floki.attribute(editor, "phx-hook") ==
               ["Bonfire.UI.Common.CustomThemeColourLive#ColourPicker"]

      assert Floki.attribute(editor, "label", "for") == ["theme-settings-user-input-primary"]

      assert Floki.attribute(editor, "hex-input input", "id") == [
               "theme-settings-user-input-primary"
             ]

      # its hook fills it, so a patch must not blank it
      assert Floki.attribute(editor, "hex-input", "phx-update") == ["ignore"]

      assert Floki.text(editor) =~ "Inherited from #{base_theme}"
      refute has_element?(view, "#theme-settings-user-reset-primary")
    end

    test "one colour is edited at a time, and its swatch closes it again", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/settings/user/appearance")
      view |> element("#theme-settings-user-custom-button") |> render_click()

      view |> element("#theme-settings-user-swatch-primary") |> render_click()
      assert has_element?(view, "#theme-settings-user-swatch-primary[aria-expanded=true]")

      view |> element("#theme-settings-user-swatch-base-content") |> render_click()
      assert has_element?(view, "[data-color-key=color-base-content]")
      refute has_element?(view, "[data-color-key=color-primary]")

      view |> element("#theme-settings-user-swatch-base-content") |> render_click()
      refute has_element?(view, "[data-color-key]")
    end

    test "saved custom colours are kept, and not applied, when I follow the instance again", %{
      conn: conn
    } do
      {:ok, view, _html} = live(conn, "/settings/user/appearance")
      view |> element("#theme-settings-user-custom-button") |> render_click()

      # what the picker's Save sends
      render_hook(view, "Bonfire.Common.Settings:put_custom_theme_token", %{
        "token" => "color-primary",
        "value" => "#123456",
        "scope" => "user"
      })

      assert_push_event(view, "set_custom_theme", %{style: "--color-primary: #123456;"})
      assert has_element?(view, "[data-role=colour_changed]")

      view |> element("#theme-settings-user-follow-button") |> render_click()
      assert_push_event(view, "set_custom_theme", %{style: ""})
      refute has_element?(view, "#theme-settings-user-custom-themes")

      view |> element("#theme-settings-user-custom-button") |> render_click()
      assert has_element?(view, "#theme-settings-user-swatch-primary[aria-label$='#123456']")
    end

    test "a stored custom colour exposes its individual reset control", %{
      conn: conn,
      alice: alice
    } do
      assert {:ok, %{__context__: %{current_user: alice}}} =
               Bonfire.Common.Settings.put([:ui, :theme, :preferred], :custom,
                 current_user: alice,
                 scope: :user
               )

      assert {:ok, %{__context__: %{current_user: _alice}}} =
               Bonfire.Common.Settings.put_raw(
                 [:ui, :theme, :custom, "color-primary"],
                 "#123456",
                 current_user: alice,
                 scope: :user
               )

      {:ok, view, _html} = live(conn, "/settings/user/appearance")

      assert has_element?(view, "#theme-settings-user-swatch-primary[aria-label$='#123456']")

      view
      |> element("#theme-settings-user-swatch-primary")
      |> render_click()

      view
      |> element("[data-color-key=color-primary] #theme-settings-user-reset-primary")
      |> render_click()

      assert_push_event(view, "set_custom_theme", %{style: ""})
      assert has_element?(view, "#theme-settings-user-swatch-primary[aria-label$='Inherited']")
    end

    test "the instance's picker has nothing to follow, and warns that its colours are everyone's" do
      original = Config.get([:ui, :theme, :preferred])
      Config.put([:ui, :theme, :preferred], :custom)
      on_exit(fn -> Config.put([:ui, :theme, :preferred], original) end)

      account = fake_account!()
      admin = fake_admin!(account)

      conn(user: admin, account: account)
      |> visit("/settings/instance/appearance")
      |> assert_has("#theme-settings-instance-custom-button[aria-pressed=true]")
      |> assert_has("#theme-settings-instance-custom-themes",
        text: "Everyone following the instance"
      )
      |> refute_has("#theme-settings-instance-follow-button")

      # and a member who follows it sees what that is
      conn(user: fake_user!(account), account: account)
      |> visit("/settings/user/appearance")
      |> assert_has("#theme-settings-user-follow-button[aria-pressed=true]", text: "Now: Custom")
    end

    test "custom radius changes apply immediately and can return to the base theme", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/settings/user/appearance")

      view
      |> element("#theme-settings-user-custom-button")
      |> render_click()

      assert_push_event(view, "set_custom_theme", %{style: ""})

      view
      |> element("#theme-settings-user-radius-box-0_5rem")
      |> render_click()

      assert_push_event(view, "set_custom_theme", %{style: "--radius-box: 0.5rem;"})
      assert has_element?(view, "#theme-settings-user-radius-box-0_5rem[checked]")

      view
      |> element("#theme-settings-user-radius-box-inherited")
      |> render_click()

      assert_push_event(view, "set_custom_theme", %{style: ""})
      assert has_element?(view, "#theme-settings-user-radius-box-inherited[checked]")
    end

    test "As a user I want to select a different font" do
      account = fake_account!()
      alice = fake_user!(account)
      conn = conn(user: alice, account: account)
      next = "/settings/user/appearance"
      {:ok, view, _html} = live(conn, next)

      view
      |> element("form[data-scope=#{font_row_id()}]")
      |> render_change(font_params("Luciole"))

      # force a refresh
      {:ok, _refreshed_view, html} = live(conn, next)

      assert html =~ "fonts/luciole.css"
      # the default Inter font CSS should not be loaded after switching
      refute html =~ "fonts/inter-latin.css"
      # the CSS variable should reflect the chosen font name
      assert html =~ ~s|--font-sans: "Luciole"|
    end

    test "As a user, the chosen font is reflected in the page <head> after a fresh load" do
      account = fake_account!()
      alice = fake_user!(account)
      conn = conn(user: alice, account: account)
      next = "/settings/user/appearance"
      {:ok, view, _html} = live(conn, next)

      view
      |> element("form[data-scope=#{font_row_id()}]")
      |> render_change(font_params("OpenDyslexic"))

      # simulate a hard refresh with a NEW conn for the same user
      fresh_conn = conn(user: alice, account: account)
      {:ok, _view, html} = live(fresh_conn, "/dashboard")

      assert html =~ "fonts/opendyslexic.css"
      refute html =~ "fonts/inter-latin.css"
      assert html =~ ~s|--font-sans: "OpenDyslexic"|
    end

    test "Changing the font pushes a set_font event so the head updates without a refresh" do
      account = fake_account!()
      alice = fake_user!(account)
      conn = conn(user: alice, account: account)
      next = "/settings/user/appearance"
      {:ok, view, _html} = live(conn, next)

      view
      |> element("form[data-scope=#{font_row_id()}]")
      |> render_change(
        Map.put(font_params("OpenDyslexic"), "_target", Enum.map(font_keys(), &to_string/1))
      )

      # Without this push, the initial `<head>` (rendered once via root.html.heex) keeps
      # the old font across LV navigations until a full HTTP refresh.
      assert_push_event(view, "set_font", %{
        font_name: "OpenDyslexic",
        href: "/fonts/opendyslexic.css"
      })
    end

    test "As a user I want to select a different language" do
      account = fake_account!()
      alice = fake_user!(account)
      conn = conn(user: alice, account: account)

      {:ok, refreshed_view, _html} = live(conn, "/dashboard")

      assert refreshed_view
             |> element("span[data-role=locale]")
             |> render() =~ "en"

      {:ok, view, _html} = live(conn, "/settings/user/appearance")
      language_row_change(view, "fr")

      # force a refresh
      {:ok, refreshed_view, _html} = live(conn, "/dashboard")

      assert refreshed_view
             |> element("span[data-role=locale]")
             |> render() =~ "fr"

      #  assert refreshed_view
      #  |> has_element?("span[data-role=locale]", "it")
    end

    # test "As a user I want to hide brand name" do
    #   account = fake_account!()
    #   alice = fake_user!(account)
    #   conn = conn(user: alice, account: account)
    #   next = "/settings/user/appearance"
    #   {:ok, view, _html} = live(conn, next)

    #   view
    #   |> element("form[data-scope=set_brand]")
    #   |> render_change(%{"Elixir.Bonfire.UI.Common.LogoLive" => %{"only_logo" => "true"}})

    #   # force a refresh
    #   {:ok, refreshed_view, _html} = live(conn, next)
    #   # open_browser(refreshed_view)

    #   refute refreshed_view
    #          |> has_element?("div[data-id=logo] div[data-scope=logo_name]")
    # end

    # test "As a user I want to change avatar shape to square" do
    #   account = fake_account!()
    #   alice = fake_user!(account)
    #   conn = conn(user: alice, account: account)
    #   next = "/settings/user/appearance"
    #   {:ok, view, _html} = live(conn, next)

    #   view
    #   |> element("form[data-scope=set_avatar_shape]")
    #   |> render_change(%{"Elixir.Bonfire.UI.Common.AvatarLive" => %{"shape" => "true"}})

    #   # force a refresh
    #   {:ok, refreshed_view, _html} = live(conn, "/@#{alice.character.username}")

    #   assert refreshed_view
    #          |> has_element?("div[data-scope=avatar]")

    #   assert refreshed_view
    #          |> has_element?("div[data-scope=avatar] div[data-square]")
    # end

    test "As a user I want to set the animal avatar" do
      account = fake_account!()
      alice = fake_user!(account)
      conn = conn(user: alice, account: account)

      # the row moved from Behaviours to the page generated from the declared Appearance settings
      conn
      |> visit("/settings/user/appearance")
      |> within("[data-role=generated_settings]", fn c ->
        uncheck(c, "Animal avatars", exact: false)
      end)

      # force a refresh
      {:ok, refreshed_view, _html} = live(conn, "/settings/user/preferences/behaviours")

      refute refreshed_view
             |> has_element?("svg[data-scope=animal_avatar]")

      # the refute above checks an element no page renders, so read back what the uncheck stored
      alice = Bonfire.Common.Repo.maybe_preload(alice, :settings, force: true)

      assert false ==
               Bonfire.Common.Settings.get([Bonfire.UI.Common.AvatarLive, :animal_avatars], nil,
                 current_user: alice,
                 one_scope_only: true
               )
    end
  end

  describe "Behaviours" do
    # test "As a user I want to hide avatar from the layout" do
    #   account = fake_account!()
    #   alice = fake_user!(account)
    #   conn = conn(user: alice, account: account)
    #   next = "/settings/user/preferences/behaviours"
    #   {:ok, view, _html} = live(conn, next)

    #   view
    #   |> element("form[data-scope=set_hide_avatar]")
    #   |> render_change(%{"Elixir.Bonfire.UI.Common.AvatarLive" => %{"hide_avatars" => "true"}})

    #   # force a refresh
    #   {:ok, refreshed_view, _html} = live(conn, next)

    #   refute refreshed_view
    #          |> has_element?("div[data-scope=sticky_menu] div[data-scope=avatar]")
    # end

    # TODO
    # test "how many items to show in feeds and other lists" do
    # end
  end

  describe "an inherited toggle value" do
    test "a member with no value of their own sees the toggle on when the instance turned it on",
         %{conn: conn} do
      # the only declared `:boolean` with `scopes: [:user, :instance]`; its default is also `true`, so the instance value is put explicitly to make it inherited
      keys = Config.keys_tree([Bonfire.UI.Common.AvatarLive, :animal_avatars])

      original = Bonfire.Common.Settings.get(keys, nil, :instance)
      on_exit(fn -> Config.put(keys, original) end)

      assert {:ok, _} =
               Bonfire.Common.Settings.put(keys, true,
                 scope: :instance,
                 skip_boundary_check: true
               )

      {:ok, view, _html} = live(conn, "/settings/user/appearance")

      assert has_element?(
               view,
               "input##{Bonfire.UI.Common.DeclaredSettingLive.dom_id(keys)}[type=checkbox][checked]"
             )
    end
  end

  describe "Hours" do
    test "the Appearance page shows the hour cycle choice, on the locale's own by default", %{
      conn: conn
    } do
      row_id = setting_row_id([:ui, :hour_cycle])

      {:ok, view, _html} = live(conn, "/settings/user/appearance")

      assert has_element?(view, "select##{row_id} option[value=locale][selected]")
      assert has_element?(view, "select##{row_id} option[value=h12]")
      assert has_element?(view, "select##{row_id} option[value=h24]")
    end

    test "choosing 24 hours saves it", %{conn: conn, alice: alice} do
      keys = Config.keys_tree([:ui, :hour_cycle])
      row_id = Bonfire.UI.Common.DeclaredSettingLive.dom_id(keys)
      {:ok, view, _html} = live(conn, "/settings/user/appearance")

      params =
        keys
        |> Bonfire.Common.Settings.LiveHandler.input_name()
        |> Enum.join()
        |> Kernel.<>("=h24")
        |> Plug.Conn.Query.decode()

      view
      |> element("form[data-scope=#{row_id}]")
      |> render_change(params)

      alice = Bonfire.Common.Repo.maybe_preload(alice, :settings, force: true)

      assert "h24" ==
               [:ui, :hour_cycle]
               |> Bonfire.Common.Settings.get(nil, current_user: alice, one_scope_only: true)
               |> to_string()

      {:ok, refreshed_view, _html} = live(conn, "/settings/user/appearance")
      assert has_element?(refreshed_view, "select##{row_id} option[value=h24][selected]")
    end
  end

  describe "no accent stored" do
    test "with no accent stored, the accent row shows the theme's own colour as chosen", %{
      conn: conn
    } do
      row_id = setting_row_id([:ui, :theme, :accent])

      {:ok, view, _html} = live(conn, "/settings/user/appearance")

      # an option with an empty value picks no accent (see `settings_select_live.sface`)
      assert has_element?(view, "select##{row_id} option[value=''][selected]")
      refute has_element?(view, "select##{row_id} option[value=blue][selected]")
    end
  end

  describe "Wording of blocks" do
    alias Bonfire.Common.Vocabulary

    @user_behaviours "/settings/user/appearance"
    @instance_behaviours "/settings/instance/appearance"
    @trending_form "form[data-scope=set_wording_trending_tags]"
    @top_discussions_form "form[data-scope=set_wording_top_discussions]"
    # the fields for one's own words, shown once "Custom…" is chosen
    @trending_words_form "form[data-scope=set_wording_words_trending_tags]"

    # what the select posts: the setting's keys, as "Elixir.Module" => nested map
    defp choose_wording(kind, preset_id),
      do: %{"Elixir.Bonfire.Common.Vocabulary" => %{to_string(kind) => to_string(preset_id)}}

    # what the form for one's own words posts
    defp type_wording(kind, phrases),
      do: %{
        "Elixir.Bonfire.Common.Vocabulary" => %{
          "custom" => %{to_string(kind) => Map.new(phrases, fn {k, v} -> {to_string(k), v} end)}
        }
      }

    # the title a preset gives its block, whatever the extension that owns it ships
    defp title_of(kind, preset_id),
      do: Vocabulary.phrase(Vocabulary.preset_for(kind, preset_id), :title)

    # the Trending block's title as the viewer sees it, rendered directly rather than read from the dashboard, since not every flavour's dashboard has the block (jacobin leaves it out). The viewer is loaded as the session loads them, so their saved settings apply
    defp trending_titles(user, account) do
      current_user = Bonfire.Me.Users.get_current(id(user), id(account))

      render_component(&Bonfire.Tag.Web.WidgetTagsLive.render/1, %{
        widget_title: nil,
        wrapper_class: nil,
        always_show_reset_btn: false,
        __context__: %{current_user: current_user, current_account: account}
      })
      |> Floki.parse_fragment!()
      |> Floki.find("[data-role=widget-heading]")
      |> Enum.map(&(&1 |> Floki.text() |> String.trim()))
    end

    # an instance-level setting is also written to the app's config, which outlives the test and the rolled back database
    setup do
      originals =
        for kind <- Vocabulary.kinds(),
            key <- [[Vocabulary, kind], [Vocabulary, :custom, kind]],
            do: {key, Config.get(key)}

      on_exit(fn -> for {key, original} <- originals, do: Config.put(key, original) end)
    end

    test "As a user I can pick another wording for the Trending block", %{
      conn: conn,
      account: account,
      alice: alice
    } do
      [default, other | _] = Vocabulary.preset_ids(:trending_tags)

      {:ok, view, _html} = live(conn, @user_behaviours)

      assert has_element?(view, "#{@trending_form} option[value=#{other}]")

      view
      |> element(@trending_form)
      |> render_change(choose_wording(:trending_tags, other))

      titles = trending_titles(alice, account)

      assert title_of(:trending_tags, other) in titles
      refute title_of(:trending_tags, default) in titles
    end

    test "every block with several wordings has its own choice, listing all of them", %{
      conn: conn
    } do
      {:ok, view, _html} = live(conn, @user_behaviours)

      assert :trending_tags in Vocabulary.kinds()
      assert :top_discussions in Vocabulary.kinds()

      for kind <- Vocabulary.kinds(), id <- Vocabulary.preset_ids(kind) ++ [:custom] do
        assert has_element?(view, "form[data-scope=set_wording_#{kind}] option[value=#{id}]"),
               "#{kind} offers #{id}"
      end
    end

    test "a block with a single wording can still be worded in one's own words", %{conn: conn} do
      Process.put(
        [:bonfire_common, Vocabulary, :kinds],
        solo: [module: Bonfire.UI.Me.RuntimeConfig, presets: %{solo: %{title: "Solo"}}]
      )

      {:ok, view, _html} = live(conn, @user_behaviours)

      assert has_element?(view, "form[data-scope=set_wording_solo] option[value=solo]")
      assert has_element?(view, "form[data-scope=set_wording_solo] option[value=custom]")
    end

    test "there are no fields for one's own words until Custom is chosen", %{conn: conn} do
      {:ok, view, _html} = live(conn, @user_behaviours)

      assert has_element?(view, @trending_form), "control: the choice is there"
      refute has_element?(view, @trending_words_form)

      view
      |> element(@trending_form)
      |> render_change(choose_wording(:trending_tags, :custom))

      # one field for each phrase of the block, whatever it has
      for key <- Vocabulary.phrase_keys(:trending_tags) do
        assert has_element?(view, "#{@trending_words_form} input[type=text][name*='[#{key}]']"),
               "a field for #{key}"
      end
    end

    test "As a user I can word the Trending block in my own words", %{
      conn: conn,
      account: account,
      alice: alice
    } do
      {:ok, view, _html} = live(conn, @user_behaviours)

      view
      |> element(@trending_form)
      |> render_change(choose_wording(:trending_tags, :custom))

      view
      |> element(@trending_words_form)
      |> render_submit(
        type_wording(:trending_tags, %{title: "What are the kids saying?", empty: ""})
      )

      titles = trending_titles(alice, account)

      assert "What are the kids saying?" in titles
      refute title_of(:trending_tags, :trending_tags) in titles
    end

    test "As an admin I word a block for the instance in my own words" do
      account = fake_account!()
      admin = fake_admin!(account)

      {:ok, view, _html} = live(conn(user: admin, account: account), @instance_behaviours)

      view
      |> element(@trending_form)
      |> render_change(choose_wording(:trending_tags, :custom))

      view
      |> element(@trending_words_form)
      |> render_submit(type_wording(:trending_tags, %{title: "What is the school yard saying?"}))

      bob = fake_user!(account)

      assert "What is the school yard saying?" in trending_titles(bob, account)
    end

    test "an instance's own wording for a block is one to choose", %{conn: conn} do
      Process.put(
        [:bonfire_common, Vocabulary, :custom_presets],
        top_discussions: %{
          school_yard: %{base: :top_discussions, title: "What do you hear in the school yard?"}
        }
      )

      {:ok, view, _html} = live(conn, @user_behaviours)

      assert has_element?(
               view,
               "#{@top_discussions_form} option",
               "What do you hear in the school yard?"
             )
    end

    test "As an admin I set the wording for the instance, and a user's own choice beats it" do
      [default, other | _] = Vocabulary.preset_ids(:trending_tags)

      account = fake_account!()
      admin = fake_admin!(account)

      {:ok, view, _html} = live(conn(user: admin, account: account), @instance_behaviours)

      view
      |> element(@trending_form)
      |> render_change(choose_wording(:trending_tags, other))

      bob = fake_user!(account)

      assert title_of(:trending_tags, other) in trending_titles(bob, account)

      carol = fake_user!(account)

      assert {:ok, %{__context__: %{current_user: carol}}} =
               Bonfire.Common.Settings.put([Vocabulary, :trending_tags], to_string(default),
                 current_user: carol,
                 scope: :user
               )

      carol_titles = trending_titles(carol, account)
      assert title_of(:trending_tags, default) in carol_titles
      refute title_of(:trending_tags, other) in carol_titles
    end
  end

  describe "Instance blocks scope switcher (#2018)" do
    test "the user/account/instance scope switcher is NOT shown on the instance blocks page" do
      account = fake_account!()
      admin = fake_admin!(account)
      conn = conn(user: admin, account: account)

      {:ok, view, _html} = live(conn, "/settings/instance/boundaries/blocked")

      # The persona switcher links to per-user/account settings that don't exist for
      # blocks (account-level blocks aren't a thing, and /settings/user/blocked has no
      # settings page → "No settings available"). So it must not be shown here. #2018
      refute view |> has_element?("a[href^='/settings/user/blocked']")
      refute view |> has_element?("a[href^='/settings/account/blocked']")
    end
  end

  describe "Instance extensions" do
    test "an admin can re-enable an extension that is disabled instance-wide" do
      account = fake_account!()
      admin = fake_admin!(account)

      {:ok, _} =
        Bonfire.Common.Settings.put([:ui, :enable_extensions_configuration], true,
          current_user: admin,
          scope: :user
        )

      # one that every flavour includes
      Process.put([:bonfire_ui_reactions, :modularity], :disabled)

      conn = conn(user: admin, account: account)

      # disconnected render, before the socket connects
      dead_html = conn |> get("/settings/instance/extensions") |> html_response(200)

      assert dead_html =~
               ~r/phx-value-extension="bonfire_ui_reactions"[^>]*phx-value-scope="instance"|phx-value-scope="instance"[^>]*phx-value-extension="bonfire_ui_reactions"/

      refute dead_html =~ "Contact the admins to enable this extension"

      {:ok, view, _html} = live(conn, "/settings/instance/extensions")

      assert view
             |> has_element?(
               "input[phx-value-extension=bonfire_ui_reactions][phx-value-scope=instance]"
             )

      # the toggle explains itself on hover, and keeps its own layout
      assert view
             |> has_element?(
               "label.tooltip.cursor-pointer[data-tip] input[phx-value-extension=bonfire_ui_reactions][phx-value-scope=instance]"
             )

      refute render(view) =~ "Contact the admins to enable this extension"
    end
  end

  # The instance's banner and description are `:edit` on the instance, which admins and instance moderators hold, not every local user (who holds `:contribute` there through `instance_care`, once `can?(_, _, :instance)` stopped failing for everyone but admins)
  @identity_path "/settings/instance/identity"

  describe "Instance configuration" do
    test "an ordinary local user doesn't get the instance banner upload", %{account: account} do
      user = fake_user!(account)

      conn(user: user, account: account)
      |> visit(@identity_path)
      |> refute_has("[data-id=upload_banner]")
    end

    test "an instance moderator does", %{account: account} do
      moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))

      conn(user: moderator, account: account)
      |> visit(@identity_path)
      |> assert_has("[data-id=upload_banner]")
      # not greyed out by the tab's read-only fieldset
      |> refute_has("fieldset[disabled] [data-id=upload_banner]")
    end

    test "an admin does", %{account: account} do
      admin = fake_admin!(account)

      conn(user: admin, account: account)
      |> visit(@identity_path)
      |> assert_has("[data-id=upload_banner]")
    end

    # a tab naming nothing falls through to the configuration page (`instance_settings_live.sface`, `{#match nil}`)
    test "an admin gets the configuration page on a tab that names nothing", %{account: account} do
      admin = fake_admin!(account)

      conn(user: admin, account: account)
      |> visit("/settings/instance/zzqx_names_nothing")
      |> assert_has("[data-role=instance_config]")
    end

    # the uploads save through `Settings.put` and its per-key check (`Bonfire.Common.Settings.LiveHandler.set_image_setting/5`), so the keys' `access:` must let in the `:edit` the upload is shown for
    test "an instance moderator's banner upload is saved", %{account: account} do
      moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))
      assert_instance_upload_saved(moderator, account, :banner, [:ui, :theme, :instance_image])
    end

    test "an admin's banner upload is saved", %{account: account} do
      admin = fake_admin!(account)
      assert_instance_upload_saved(admin, account, :banner, [:ui, :theme, :instance_image])
    end

    test "an instance moderator's icon upload is saved", %{account: account} do
      moderator = Bonfire.Me.Fake.instance_moderator!(fake_user!(account))
      assert_instance_upload_saved(moderator, account, :icon, [:ui, :theme, :instance_icon])
    end

    test "an admin's sign-in layout is saved", %{account: account} do
      # "two_panels" is offered by the flavour that lists it (Jacobin's config)
      Process.put([:bonfire, :ui, :auth_layouts], ["minimal", "two_panels"])
      admin = fake_admin!(account)
      original = Bonfire.Common.Settings.get([:ui, :auth, :layout], nil, :instance)
      on_exit(fn -> Config.put([:ui, :auth, :layout], original) end)

      conn(user: admin, account: account)
      |> visit("/settings/instance/branding")
      |> select("Login / Signup page layout", option: "Two panels")

      assert Bonfire.Common.Settings.get([:ui, :auth, :layout], nil, :instance) == "two_panels"
    end

    test "without a flavour listing it, two panels isn't offered and a stored one reads as minimal",
         %{account: account} do
      Process.put([:bonfire, :ui, :auth_layouts], ["minimal"])
      original = Config.get([:ui, :auth, :layout])
      on_exit(fn -> Config.put([:ui, :auth, :layout], original) end)
      Config.put([:ui, :auth, :layout], "two_panels")

      assert Bonfire.UI.Me.AuthLayoutLive.layout() == "minimal"

      conn = conn(user: fake_admin!(account), account: account)

      # one layout leaves nothing to choose: no select, on the Auth tab or the generated Identity page
      conn
      |> visit("/settings/instance/branding")
      |> refute_has("[name='ui[auth][layout]']")
      |> refute_has("*", text: "Project branding image")

      conn
      |> visit("/settings/instance/identity")
      |> refute_has("*", text: "Login / Signup page layout")
    end

    # the mailer reads only the MAIL_* env vars, so a form saving mail settings would change nothing
    test "an admin doesn't get the email configuration, which only env vars set", %{
      account: account
    } do
      admin = fake_admin!(account)

      conn(user: admin, account: account)
      |> visit("/settings/instance/configuration")
      |> assert_has("[data-role=instance_config]")
      |> refute_has("input[name*=mail_key]")
      |> refute_has("*", text: "Email Configuration")
    end
  end

  # the font row is generated from its declaration on the Appearance page (moved from Behaviours), so its form id and input name come from the keys the registry holds
  defp font_keys, do: Config.keys_tree([:ui, :font_family])

  defp font_row_id, do: Bonfire.UI.Common.DeclaredSettingLive.dom_id(font_keys())

  defp font_params(font) do
    font_keys()
    |> Bonfire.Common.Settings.LiveHandler.input_name()
    |> Enum.join()
    |> Kernel.<>("=" <> font)
    |> Plug.Conn.Query.decode()
  end

  # uploads an image as `user` on the instance Identity page through the upload's label, and checks `keys` now holds a new URL at instance scope
  defp assert_instance_upload_saved(
         user,
         account,
         upload,
         keys
       ) do
    original = Bonfire.Common.Settings.get(keys, nil, :instance)
    on_exit(fn -> Config.put(keys, original) end)

    file = Path.expand("../../../bonfire_files/test/fixtures/600x800.png", __DIR__)

    {scope, label} =
      case upload do
        :banner -> {"form[data-scope=upload_banner_form]", "Upload a background image"}
        :icon -> {"[data-id=upload_icon]", "Upload or drop"}
      end

    conn(user: user, account: account)
    |> visit(@identity_path)
    |> within(scope, &PhoenixTest.upload(&1, label, file, exact: false))

    stored = Bonfire.Common.Settings.get(keys, nil, :instance)
    assert is_binary(stored) and stored != original, "stored: #{inspect(stored)}"
  end

  describe "Instance icon" do
    test "uses the high-resolution instance icon uploader", %{account: account} do
      original_icon = Config.get([:ui, :theme, :instance_icon])

      on_exit(fn ->
        Config.put([:ui, :theme, :instance_icon], original_icon)
      end)

      admin = fake_admin!(account)
      conn = conn(user: admin, account: account)
      {:ok, view, _html} = live(conn, @identity_path)

      file =
        Path.expand(
          "../../../bonfire_files/test/fixtures/600x800.png",
          __DIR__
        )

      icon =
        file_input(view, "[data-id=upload_icon]", :icon, [
          %{
            last_modified: 1_594_171_879_000,
            name: "instance-icon.png",
            content: File.read!(file),
            type: "image/png"
          }
        ])

      html = render_upload(icon, "instance-icon.png")
      assert html =~ "/instance_icons/"

      icon_url =
        Bonfire.Common.Settings.get(
          [:bonfire, :ui, :theme, :instance_icon],
          nil,
          :instance
        )

      assert icon_url =~ "/instance_icons/"
    end
  end

  describe "User federation-mode selector (#2056, shared component)" do
    setup do
      # Instance federation settings persist in Application env / DB and are NOT rolled back by the
      # Ecto sandbox, so earlier tests in this describe (e.g. "instance manual"/"instance allowlist")
      # leak their restrictive instance mode into later tests — clamping/hiding the `true` and
      # `allowlist_only` user cards. Reset to the open default before each test so the highlight
      # tests see all four cards reflect the user's own saved choice. See bonfire-app#2056.
      Bonfire.Federate.ActivityPub.set_allowlist_only(:instance, false)
      instance_config = Application.get_env(:activity_pub, :instance)
      Bonfire.Federate.ActivityPub.set_federating(:instance, true)

      # the saved mode lands in Application env, which the sandbox doesn't roll back: put back what was there, without the DB, since `on_exit` runs after the test's sandbox connection is gone
      on_exit(fn -> Application.put_env(:activity_pub, :instance, instance_config) end)

      # this never reset anything: the `Settings.set` inside it queries the DB from a process the sandbox no longer allows, and the unawaited Task hides the failure
      # on_exit(fn ->
      #   parent = self()
      #
      #   Task.start(fn ->
      #     Ecto.Adapters.SQL.Sandbox.allow(Bonfire.Common.Repo, parent, self())
      #     Bonfire.Federate.ActivityPub.set_allowlist_only(:instance, false)
      #   end)
      # end)

      account = fake_account!()
      alice = fake_user!(account)
      conn = conn(user: alice, account: account)
      {:ok, conn: conn, alice: alice, account: account}
    end

    # --- option visibility, constrained by the instance's own mode ---

    test "instance open → all four user options are offered", %{conn: conn} do
      Bonfire.Federate.ActivityPub.set_federating(:instance, true)

      {:ok, view, _html} = live(conn, "/settings/user/safety")

      for value <- ["true", "allowlist_only", "manual", "false"] do
        assert view
               |> has_element?("input[name='activity_pub[user_federating]'][value=#{value}]"),
               "expected the #{value} option to be offered"
      end
    end

    test "instance allowlist-only → the Open option is hidden", %{conn: conn} do
      Bonfire.Federate.ActivityPub.set_allowlist_only(:instance, true)

      {:ok, view, _html} = live(conn, "/settings/user/safety")

      refute view |> has_element?("input[name='activity_pub[user_federating]'][value=true]")

      assert view
             |> has_element?("input[name='activity_pub[user_federating]'][value=allowlist_only]")

      assert view |> has_element?("input[name='activity_pub[user_federating]'][value=manual]")
      assert view |> has_element?("input[name='activity_pub[user_federating]'][value=false]")
    end

    test "instance off → no federation setting is offered, and the others stay", %{conn: conn} do
      conn
      |> visit("/settings/user/safety")
      |> assert_has("*", text: "Enable federation?")
      |> assert_has("*", text: "Forward flags to remote instances by default")

      Bonfire.Federate.ActivityPub.set_federating(:instance, false)

      conn
      |> visit("/settings/user/safety")
      |> refute_has("*", text: "Enable federation?")
      |> refute_has("*", text: "Forward flags to remote instances by default")
      |> assert_has("*", text: "Discoverability")
      |> assert_has("*", text: "Hide notifications and messages from")

      # admins still set the instance's default
      assert Bonfire.UI.Me.SafetyFederationLive.relevant?(%{settings_scope: :instance})
    end

    test "instance manual → only manual and disabled are offered", %{conn: conn} do
      Bonfire.Common.Settings.set([activity_pub: [instance: [federating: :manual]]],
        scope: :instance,
        skip_boundary_check: true
      )

      {:ok, view, _html} = live(conn, "/settings/user/safety")

      refute view |> has_element?("input[name='activity_pub[user_federating]'][value=true]")

      refute view
             |> has_element?("input[name='activity_pub[user_federating]'][value=allowlist_only]")

      assert view |> has_element?("input[name='activity_pub[user_federating]'][value=manual]")
      assert view |> has_element?("input[name='activity_pub[user_federating]'][value=false]")
    end

    # --- highlight reflects the user's saved (effective) choice ---

    for {stored, expected_value} <- [
          {true, "true"},
          {:allowlist_only, "allowlist_only"},
          {:manual, "manual"},
          {false, "false"}
        ] do
      @stored stored
      @expected_value expected_value

      test "saved user mode #{inspect(@stored)} highlights the #{@expected_value} card",
           %{conn: conn, alice: alice} do
        Bonfire.Common.Settings.put([:activity_pub, :user_federating], @stored,
          current_user: alice
        )

        {:ok, view, _html} = live(conn, "/settings/user/safety")

        assert view
               |> has_element?(
                 "input[name='activity_pub[user_federating]'][value=#{@expected_value}][checked]"
               ),
               "expected the #{@expected_value} card to be checked"
      end
    end
  end

  describe "Privacy & Settings" do
    test "default boundary" do
      account = fake_account!()
      alice = fake_user!(account)
      conn = conn(user: alice, account: account)
      {:ok, view, _html} = live(conn, "/settings/user/bonfire_ui_boundaries")

      # The picker is a select-style dropdown: the currently-selected audience
      # is shown in the dropdown trigger (not as a highlighted grid tile).
      # Default is "public", so the trigger should read "Public".
      assert view
             |> has_element?(
               "[data-scope=safety_boundary_default] #boundaries_general_access_list_trigger",
               "Public"
             )

      # ...and the selected option in the panel carries a check marker.
      assert view
             |> has_element?(
               "[data-scope=safety_boundary_default] button[data-scope=public_boundary] [iconify='ph:check-bold']"
             )

      refute view
             |> has_element?(
               "[data-scope=safety_boundary_default] button[data-scope=local_boundary] [iconify='ph:check-bold']"
             )

      # The options live in the (DOM-rendered) dropdown panel; pick "Local".
      view
      |> element("[data-scope=safety_boundary_default] button[data-scope=local_boundary]")
      |> render_click()

      # open_browser(view)
      {:ok, refreshed_view, _html} = live(conn, "/settings/user/bonfire_ui_boundaries")

      # After selecting, the trigger reflects the new default audience...
      assert refreshed_view
             |> has_element?(
               "[data-scope=safety_boundary_default] #boundaries_general_access_list_trigger",
               "Local"
             )

      # ...and the check marker moves to the newly-selected option.
      assert refreshed_view
             |> has_element?(
               "[data-scope=safety_boundary_default] button[data-scope=local_boundary] [iconify='ph:check-bold']"
             )
    end
  end

  describe "Safety - hide notifications and messages from" do
    # the same switches as notification preferences and the messages list, in place of the old "Who can reach me by direct message" select
    test "shows a switch per audience, and not the old direct message select", %{conn: conn} do
      conn
      |> visit("/settings/user/safety")
      |> assert_has("#notification-audiences", text: "Hide notifications and messages from")
      |> assert_has("#notification-audience-not_followed")
      |> refute_has("[data-scope=set_dm_privacy]")
    end
  end

  describe "Safety - keyword filter (SettingsListLive)" do
    # the ported keyword filter reads/writes this setting as a list of strings
    @keyword_keys [:activity_pub, :mrf_keyword, :reject]
    @warn_keys [:activity_pub, :mrf_keyword, :warn]
    @safety_path "/settings/user/safety"

    test "adding a keyword shows it as a chip and persists across a reload", %{conn: conn} do
      conn
      |> visit(@safety_path)
      |> within("#filter_keywords_reject", fn session ->
        session
        |> fill_in("Hide completely", with: "spammy")
        |> click_button("Add")
      end)
      |> assert_has("#filter_keywords", text: "spammy")

      # a fresh visit reads it back through the component's real Settings path, proving it persisted
      # (not just the in-memory assign)
      conn
      |> visit(@safety_path)
      |> assert_has("#filter_keywords", text: "spammy")
    end

    test "a bulk paste splits comma/newline-separated keywords into separate chips", %{conn: conn} do
      conn
      |> visit(@safety_path)
      |> within("#filter_keywords_reject", fn session ->
        session
        |> fill_in("Hide completely", with: "alpha, beta\ngamma")
        |> click_button("Add")
      end)
      |> assert_has("#filter_keywords li", text: "alpha")
      |> assert_has("#filter_keywords li", text: "beta")
      |> assert_has("#filter_keywords li", text: "gamma")
    end

    test "removing a keyword drops the chip and stops persisting it", %{conn: conn, alice: alice} do
      {:ok, _} =
        Bonfire.Common.Settings.put(@keyword_keys, ["removeme"],
          current_user: alice,
          scope: :user
        )

      conn
      |> visit(@safety_path)
      |> assert_has("#filter_keywords", text: "removeme")
      |> within("#filter_keywords_reject", fn session ->
        click_button(session, "Remove: removeme")
      end)
      |> refute_has("#filter_keywords li", text: "removeme")

      # the removal persists: a fresh visit no longer shows it
      conn
      |> visit(@safety_path)
      |> refute_has("#filter_keywords li", text: "removeme")
    end

    test "keywords are kept as typed, so a number or a capitalised word still hides posts", %{
      conn: conn,
      alice: alice
    } do
      conn
      |> visit(@safety_path)
      |> within("#filter_keywords_reject", fn session ->
        session
        |> fill_in("Hide completely", with: "2026, Enum")
        |> click_button("Add")
      end)

      conn
      |> visit(@safety_path)
      |> assert_has("#filter_keywords li", text: "2026")
      |> assert_has("#filter_keywords li", text: "Enum")

      # stored as typed: not the number 2026 and the module `Enum`
      alice = Bonfire.Common.Repo.preload(alice, :settings, force: true)
      assert get_in(alice.settings.json, @keyword_keys) == ["2026", "Enum"]

      author = fake_user!()

      {:ok, _} =
        Bonfire.Posts.publish(
          current_user: author,
          post_attrs: %{post_content: %{html_body: "the 2026 recap"}},
          boundary: "public"
        )

      alice = Bonfire.Common.Repo.preload(alice, :settings, force: true)

      refute :explore
             |> Bonfire.Social.FeedLoader.feed_postloaded(limit: 20, current_user: alice)
             |> Bonfire.Social.FeedLoader.feed_contains?("the 2026 recap", postload: false)
    end

    test "a person's keywords don't include the instance's", %{conn: conn} do
      # an instance save also puts the list into the app config, which every later test reads: put back exactly what was there (the stored row goes with the test's transaction)
      previous_config = Application.get_env(:activity_pub, :mrf_keyword)

      on_exit(fn ->
        if previous_config,
          do: Application.put_env(:activity_pub, :mrf_keyword, previous_config),
          else: Application.delete_env(:activity_pub, :mrf_keyword)
      end)

      {:ok, _} =
        Bonfire.Common.Settings.put_raw(@keyword_keys, ["instancewide"],
          scope: :instance,
          skip_boundary_check: true
        )

      conn
      |> visit(@safety_path)
      |> refute_has("#filter_keywords li", text: "instancewide")
    end

    test "a person's list says what it hides and how * works", %{conn: conn} do
      conn
      |> visit(@safety_path)
      |> assert_has("#filter_keywords", text: "Hide posts with these words.")
      |> assert_has("#filter_keywords", text: "spam* hides spammer and spamming")
      |> assert_has("#filter_keywords", text: "*spam* also hides antispam and antispammer")
      |> assert_has("#filter_keywords", text: "so cool also catches C00L")
      |> refute_has("#filter_keywords", text: "Posts from other instances with these words")
    end

    test "the instance's list says what happens to posts from other instances and to local ones",
         %{account: account} do
      conn(user: fake_admin!(account), account: account)
      |> visit("/settings/instance/safety")
      |> assert_has("#filter_keywords",
        text: "Posts from other instances with these words are rejected."
      )
      |> assert_has("#filter_keywords",
        text: "Local posts with them are hidden from everyone except the author."
      )
      |> refute_has("#filter_keywords", text: "Hide posts with these words.")
    end

    test "a second list hides behind a warning, kept as typed, at each scope", %{
      conn: conn,
      alice: alice,
      account: account
    } do
      conn
      |> visit(@safety_path)
      |> within("#filter_keywords_warn", fn session ->
        session
        |> fill_in("Hide behind a warning", with: "2026, spoilers")
        |> click_button("Add")
      end)

      conn
      |> visit(@safety_path)
      |> assert_has("#filter_keywords_warn li", text: "spoilers")
      |> refute_has("#filter_keywords_reject li", text: "spoilers")
      |> assert_has("#filter_keywords_warn", text: "behind a warning")

      alice = Bonfire.Common.Repo.preload(alice, :settings, force: true)
      assert get_in(alice.settings.json, @warn_keys) == ["2026", "spoilers"]

      # the instance's: an instance save also puts the lists into the app config, which every later test reads
      previous_config = Application.get_env(:activity_pub, :mrf_keyword)

      on_exit(fn ->
        if previous_config,
          do: Application.put_env(:activity_pub, :mrf_keyword, previous_config),
          else: Application.delete_env(:activity_pub, :mrf_keyword)
      end)

      admin_conn = conn(user: fake_admin!(account), account: account)

      admin_conn
      |> visit("/settings/instance/safety")
      |> within("#filter_keywords_warn", fn session ->
        session
        |> fill_in("Hide behind a warning", with: "instancewarn")
        |> click_button("Add")
      end)

      admin_conn
      |> visit("/settings/instance/safety")
      |> assert_has("#filter_keywords_warn li", text: "instancewarn")
      |> assert_has("#filter_keywords_warn", text: "behind a warning")
    end

    test "a keyword moves from one list to the other, and back", %{conn: conn, alice: alice} do
      {:ok, _} =
        Bonfire.Boundaries.BlockKeywords.put_block_keywords_settings(["alpha", "beta"],
          current_user: alice
        )

      conn
      |> visit(@safety_path)
      |> within("#filter_keywords_reject", fn session ->
        click_button(session, "Move alpha to Hide behind a warning")
      end)
      |> assert_has("#filter_keywords_warn li", text: "alpha")
      |> refute_has("#filter_keywords_reject li", text: "alpha")

      conn
      |> visit(@safety_path)
      |> assert_has("#filter_keywords_warn li", text: "alpha")
      |> refute_has("#filter_keywords_reject li", text: "alpha")
      |> assert_has("#filter_keywords_reject li", text: "beta")

      alice = Bonfire.Common.Repo.preload(alice, :settings, force: true)
      assert get_in(alice.settings.json, @keyword_keys) == ["beta"]
      assert get_in(alice.settings.json, @warn_keys) == ["alpha"]

      conn
      |> visit(@safety_path)
      |> within("#filter_keywords_warn", fn session ->
        click_button(session, "Move alpha to Hide completely")
      end)
      |> assert_has("#filter_keywords_reject li", text: "alpha")
      |> refute_has("#filter_keywords_warn li", text: "alpha")

      alice = Bonfire.Common.Repo.preload(alice, :settings, force: true)
      assert get_in(alice.settings.json, @keyword_keys) == ["beta", "alpha"]
      assert get_in(alice.settings.json, @warn_keys) == []
    end

    test "adding a keyword that is in the other list moves it, so it is never in both", %{
      conn: conn,
      alice: alice
    } do
      {:ok, _} =
        Bonfire.Boundaries.BlockKeywords.put_block_keywords_settings(["alpha"],
          current_user: alice
        )

      conn
      |> visit(@safety_path)
      |> within("#filter_keywords_warn", fn session ->
        session
        |> fill_in("Hide behind a warning", with: "alpha")
        |> click_button("Add")
      end)
      |> assert_has("#filter_keywords_warn li", text: "alpha")
      |> refute_has("#filter_keywords_reject li", text: "alpha")

      alice = Bonfire.Common.Repo.preload(alice, :settings, force: true)
      assert get_in(alice.settings.json, @keyword_keys) == []
      assert get_in(alice.settings.json, @warn_keys) == ["alpha"]
    end
  end

  describe "Instance banner branding" do
    @banner_as_icon_keys [:ui, :theme, :banner_as_icon]

    setup %{account: account} do
      orig = Config.get(@banner_as_icon_keys)
      on_exit(fn -> Config.put(@banner_as_icon_keys, orig) end)
      %{conn: conn(user: fake_admin!(account), account: account)}
    end

    test "an admin turns on the banner as the top-left icon from the branding tab", %{conn: conn} do
      refute Config.get(@banner_as_icon_keys)

      conn
      |> visit("/settings/instance/branding")
      |> wait_async()
      |> check("Use the banner instead of the icon", exact: false)
      |> wait_async()

      assert Config.get(@banner_as_icon_keys) == true
    end

    # the banner is the guest Home's: About starts with its own heading
    test "the about page shows no banner", %{conn: conn} do
      conn
      |> visit("/about")
      |> wait_async()
      |> assert_has("#about-title")
      |> refute_has("[data-role=guest-board-banner]")
    end
  end

  describe "Instance signup email-domain allowlist" do
    @domains_keys [Bonfire.Me.Accounts, :allowed_email_domains]
    @domains_path "/settings/instance/registration"

    defp domains_row, do: "##{setting_row_id(@domains_keys)}"

    @passwordless_locked_text "Always on while signups are limited to certain email domains or sign-in services"

    setup %{account: account} do
      orig = Config.get(@domains_keys)
      on_exit(fn -> Config.put(@domains_keys, orig) end)
      %{conn: conn(user: fake_admin!(account), account: account)}
    end

    test "an admin adds a domain: it normalizes, persists, and turns the gate on", %{conn: conn} do
      refute Bonfire.Me.Accounts.signup_domain_gate_active?()

      conn
      |> visit(@domains_path)
      |> within(domains_row(), fn session ->
        session
        |> fill_in("Restrict signups to email domains", with: "MyOrg.com")
        |> click_button("Add")
      end)
      |> assert_has(domains_row(), text: "myorg.com")

      assert Bonfire.Me.Accounts.signup_domain_gate_active?()
      assert Bonfire.Me.Accounts.email_on_allowed_domain?("someone@myorg.com")

      # persists across a reload
      conn
      |> visit(@domains_path)
      |> assert_has(domains_row(), text: "myorg.com")
    end

    # the page draws the folded row, the list inside it is a component of its own
    test "the folded row shows the domains as they are added and removed", %{conn: conn} do
      folded = "#{domains_row()}_drill > summary"

      conn
      |> visit(@domains_path)
      |> refute_has(folded, text: "myorg.com")
      |> within(domains_row(), fn session ->
        session
        |> fill_in("Restrict signups to email domains", with: "myorg.com")
        |> click_button("Add")
      end)
      |> assert_has(folded, text: "myorg.com")
      |> within(domains_row(), fn session -> click_button(session, "Remove: myorg.com") end)
      |> refute_has(folded, text: "myorg.com")
    end

    test "removing the last domain turns the gate back off", %{conn: conn} do
      conn
      |> visit(@domains_path)
      |> within(domains_row(), fn session ->
        session
        |> fill_in("Restrict signups to email domains", with: "myorg.com")
        |> click_button("Add")
      end)
      |> assert_has(domains_row(), text: "myorg.com")
      |> within(domains_row(), fn session ->
        click_button(session, "Remove: myorg.com")
      end)
      |> refute_has("#{domains_row()} li", text: "myorg.com")

      refute Bonfire.Me.Accounts.signup_domain_gate_active?()
    end

    test "checking a sign-in service trusts it for new accounts", %{conn: conn} do
      trusted_keys = [Bonfire.Me.Accounts, :trusted_signup_providers]
      orig = Config.get(trusted_keys)
      on_exit(fn -> Config.put(trusted_keys, orig) end)

      # a configured OAuth provider, so the page lists it
      Process.put([:bonfire_open_id, :oauth2_providers],
        github: [display_name: "GitHub", redirect_uri: "/openid/client/github"]
      )

      refute "github" in Bonfire.Me.Accounts.trusted_signup_providers()

      conn
      |> visit(@domains_path)
      |> check("GitHub")

      assert "github" in Bonfire.Me.Accounts.trusted_signup_providers()
    end

    test "while a domain is set, a fresh load shows passwordless as required (not editable)", %{
      conn: conn
    } do
      Bonfire.Common.Settings.put(@domains_keys, ["myorg.com"],
        scope: :instance,
        skip_boundary_check: true
      )

      conn
      |> visit(@domains_path)
      |> assert_has("div", text: @passwordless_locked_text)
    end

    test "while only a sign-in service is trusted, a fresh load shows passwordless as required (not editable)",
         %{conn: conn} do
      Process.put([:bonfire_me, Bonfire.Me.Accounts, :trusted_signup_providers], [:github])
      refute Bonfire.Me.Accounts.signup_domain_gate_active?()

      conn
      |> visit(@domains_path)
      |> assert_has("div", text: @passwordless_locked_text)
    end
  end

  describe "Federation mode section without the federation extension" do
    setup do
      account = fake_account!()
      admin = fake_admin!(account)
      {:ok, conn: conn(user: admin, account: account)}
    end

    # the federation mode, signed requests and signature algorithms are on the federation extension's own instance settings page; signed requests are the generated row of their declared key
    test "the instance settings offer the federation settings only when the extension is enabled",
         %{conn: conn} do
      reject_unsigned =
        "#" <> Bonfire.UI.Common.DeclaredSettingLive.dom_id([:activity_pub, :reject_unsigned])

      conn
      |> visit("/settings/instance/bonfire_federate_activitypub")
      |> wait_async()
      |> assert_has("#federation_mode_options_instance")
      |> assert_has(reject_unsigned)
      |> assert_has("#http_signature_algs")

      Process.put([:bonfire_federate_activitypub, :modularity], :disabled)

      conn
      |> visit("/settings/instance/bonfire_federate_activitypub")
      |> wait_async()
      |> refute_has("#federation_mode_options_instance")
      |> refute_has(reject_unsigned)
      |> refute_has("#http_signature_algs")
    end

    test "the user's privacy & safety settings offer the federation mode only when the extension is enabled",
         %{conn: conn} do
      conn
      |> visit("/settings/user/safety")
      |> wait_async()
      |> assert_has("[id^=federation_mode_options_]")
      |> assert_has("*", text: "Enable federation?")

      Process.put([:bonfire_federate_activitypub, :modularity], :disabled)

      conn
      |> visit("/settings/user/safety")
      |> wait_async()
      |> assert_has("[data-role=generated_settings][data-category=safety]")
      |> refute_has("[id^=federation_mode_options_]")
      |> refute_has("*", text: "Enable federation?")
    end
  end

  # a change of the Preferred language row of a page generated from declarations, posted under the name its select has
  defp language_row_change(view, locale) do
    row =
      Bonfire.UI.Common.DeclaredSettingLive.dom_id(
        Bonfire.Common.Config.keys_tree([Bonfire.Common.Localise.Cldr, :default_locale])
      )

    [name] =
      view
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.attribute("form[data-scope=#{row}] select", "name")

    view
    |> element("form[data-scope=#{row}]")
    |> render_change(Plug.Conn.Query.decode("#{name}=#{locale}"))
  end
end
