defmodule Bonfire.UI.Me.SiteStudioTest do
  @moduledoc "The site design Studio (`/settings/instance/site`) and its preview of the guest Home (`/settings/instance/site/preview`), and what its settings change for visitors."
  use Bonfire.UI.Me.ConnCase, async: false

  # guest pages are checked on the static render (`get_conn_render`), as in `GuestPublicBoardTest`: a guest has no LiveView socket

  doctest Bonfire.UI.Me.SiteStudioLive

  @studio "/settings/instance/site"
  @preview "/settings/instance/site/preview"
  @links [:ui, :theme, :instance_welcome, :links]

  # instance-scope settings are mirrored into the global Application env, which the sandbox doesn't roll back, so the ones with no config default are cleared before and after each test (as in `DashboardSettingsTest`)
  @instance_keys [
    [:ui, :theme, :guest_corners],
    [:ui, :theme, :guest_announcement],
    [:ui, :theme, :guest_announcement_on],
    [:ui, :theme, :guest_header],
    [:ui, :theme, :accent],
    # the homepage's widgets, which the Homepage tab edits
    [Bonfire.Web.Views.HomeLive, :include],
    [:ui, :widget_order, :home_main_widgets]
  ]

  defp clear_instance_settings do
    for keys <- @instance_keys, Bonfire.Common.Config.get(keys, nil) != nil do
      [otp_app | keys] = Bonfire.Common.Config.keys_tree(keys)
      Bonfire.Common.Config.delete(keys, otp_app)
    end
  end

  # keys with a config default can't be cleared (that would drop the default): put back what was there
  defp restore_on_exit(keys_list) do
    originals = Enum.map(keys_list, &{&1, Bonfire.Common.Config.get(&1)})

    on_exit(fn ->
      Enum.each(originals, fn {keys, value} -> Bonfire.Common.Config.put(keys, value) end)
    end)
  end

  setup do
    clear_instance_settings()
    on_exit(&clear_instance_settings/0)

    admin_account = fake_account!()
    admin = fake_admin!(admin_account)

    account = fake_account!()
    me = fake_user!(account)

    {:ok,
     admin_conn: conn(user: admin, account: admin_account),
     conn: conn(user: me, account: account),
     admin: admin,
     admin_account: admin_account,
     me: me,
     account: account}
  end

  defp reload(account),
    do: Bonfire.Common.Config.repo().get!(Bonfire.Data.Identity.Account, account.id)

  defp accent_of(conn),
    do:
      conn
      |> html_response(200)
      |> Floki.parse_document!()
      |> Floki.attribute("html", "data-accent")

  # the live plug as a live connection runs it (connected, no HTTP plug before it)
  defp live_plug(assigns) do
    socket = %Phoenix.LiveView.Socket{
      transport_pid: self(),
      assigns: Map.merge(%{__changed__: %{}, flash: %{}}, assigns)
    }

    Bonfire.UI.Me.LivePlugs.InstanceConfigureRequired.mount(nil, %{}, socket)
  end

  describe "the Studio" do
    test "opens full-screen for an admin, with the preview, the Look and Homepage panels, and Publish",
         %{admin_conn: admin_conn} do
      {:ok, view, _html} = live(admin_conn, @studio)

      assert has_element?(view, "#site_studio iframe#site_preview[src='#{@preview}'][title]")
      assert has_element?(view, "[data-studio-panel=look] #site_studio_accent_form")
      assert has_element?(view, "[data-studio-panel=look] #site_studio_corners_form")
      assert has_element?(view, "[data-studio-panel=homepage]")
      # the homepage's widgets are edited in the main area, not the panel
      assert has_element?(view, "#site_studio_homepage [data-role=widget_areas]")
      refute has_element?(view, "aside [data-role=widget_areas]")
      assert has_element?(view, "[data-role=publish]")
      # its own screen: no app sidebar
      refute has_element?(view, "[data-id=secondary_sidebar_widgets]")
    end

    test "its tabs and preview size are radio groups that get the keyboard hook", %{
      admin_conn: admin_conn
    } do
      {:ok, view, _html} = live(admin_conn, @studio)

      assert has_element?(view, "#site_studio_tabs[phx-hook=RadioGroup][role=radiogroup]")
      assert has_element?(view, "#site_studio_devices[phx-hook=RadioGroup][role=radiogroup]")
    end

    test "is linked from the instance settings", %{admin_conn: admin_conn} do
      {:ok, view, _html} = live(admin_conn, "/settings/instance")
      assert has_element?(view, "[data-role=settings_nav_section] a[href='#{@studio}']")
    end

    # the bare page is the intro
    test "leads back to the instance Configuration", %{admin_conn: admin_conn} do
      {:ok, view, _html} = live(admin_conn, @studio)
      assert has_element?(view, "#site_studio a[href='/settings/instance/configuration']")
    end

    test "isn't for someone who can't configure the instance", %{conn: conn} do
      assert conn |> get(@studio) |> redirected_to() == "/"
      assert conn |> get(@preview) |> redirected_to() == "/"
    end

    test "saving a setting there asks the preview to reload, and visitors get it", %{
      admin_conn: admin_conn
    } do
      {:ok, view, _html} = live(admin_conn, @studio)

      view
      |> form("#site_studio_corners_form", %{"ui" => %{"theme" => %{"guest_corners" => "round"}}})
      |> render_change()

      assert_push_event(view, "site_studio:reload", %{})
      assert has_element?(view, "[data-role=publish_status]", "Unpublished changes")
      # and its tile shows the choice (it comes back saved as the atom `:round`)
      assert has_element?(view, "input[name='ui[theme][guest_corners]'][value=round][checked]")

      conn()
      |> get_conn_render("/")
      |> assert_has("#guest-board[data-corners=round]")
    end

    test "an accent saved there is the instance's, and doesn't restyle the admin's own screen", %{
      admin_conn: admin_conn
    } do
      {:ok, view, _html} = live(admin_conn, @studio)

      view
      |> form("#site_studio_accent_form", %{"ui" => %{"theme" => %{"accent" => "moss"}}})
      |> render_change(%{"_target" => ["ui", "theme", "accent"]})

      refute_push_event(view, "set_accent", %{accent: "moss"})
      assert Bonfire.Common.Config.get([:ui, :theme, :accent]) == "moss"

      # visitors, and the preview, get it rather than the admin's own
      assert accent_of(conn() |> get("/")) == ["moss"]
      assert accent_of(admin_conn |> get(@preview)) == ["moss"]
    end

    test "the theme an admin picks for the instance applies to visitors as to members", %{
      admin_conn: admin_conn,
      conn: member_conn
    } do
      original = Bonfire.Common.Config.get([:ui, :theme], [])
      on_exit(fn -> Bonfire.Common.Config.put([:ui, :theme], original) end)

      # a public page members are not redirected away from, as they are from the homepage
      look = fn conn ->
        [root] =
          conn
          |> get("/about")
          |> html_response(200)
          |> Floki.parse_document!()
          |> Floki.find("html")

        Map.new(["data-theme", "data-theme-mode", "style"], fn name ->
          {name, root |> Floki.attribute(name) |> List.first()}
        end)
      end

      {:ok, view, _html} = live(admin_conn, "/settings/instance/appearance")

      view |> element("#theme-settings-instance-light-button") |> render_click()

      assert %{"data-theme" => "light", "data-theme-mode" => "fixed"} = look.(member_conn)
      assert look.(conn()) == look.(member_conn)

      # their own colours, eg. a white background
      view |> element("#theme-settings-instance-custom-button") |> render_click()

      render_hook(view, "Bonfire.Common.Settings:put_custom_theme_token", %{
        "token" => "color-base-100",
        "value" => "#ffffff",
        "scope" => "instance"
      })

      assert look.(member_conn)["style"] =~ "--color-base-100: #ffffff;"
      assert look.(conn()) == look.(member_conn)
    end

    test "a typeface saved there is the instance's, and doesn't change the admin's own font", %{
      admin_conn: admin_conn
    } do
      restore_on_exit([[:ui, :font_family]])
      {:ok, view, _html} = live(admin_conn, @studio)

      view
      |> form("#site_studio_font_form", %{"ui" => %{"font_family" => "Luciole"}})
      |> render_change(%{"_target" => ["ui", "font_family"]})

      refute_push_event(view, "set_font", %{})
      assert Bonfire.Common.Config.get([:ui, :font_family]) == "Luciole"
    end

    test "Publish clears the saved copies of every guest page", %{admin_conn: admin_conn} do
      # a stand-in for the saved pages' folder, as in `DashboardSettingsTest`: Publish deletes files there
      dir =
        Path.join(System.tmp_dir!(), "site_studio_static_#{System.unique_integer([:positive])}")

      on_exit(fn -> File.rm_rf(dir) end)
      Process.put([:bonfire_ui_common, Bonfire.UI.Common.StaticGenerator, :output_dir], dir)

      Process.register(self(), :widgets_http_purge_test)

      Process.put([:bonfire_common, Bonfire.Common.Cache.HTTPPurge, :adapters], [
        Bonfire.UI.Me.Test.RecordingHTTPPurge
      ])

      for page <- ["index.html", "about/index.html", "about/rules/index.html"] do
        File.mkdir_p!(Path.dirname(Path.join(dir, page)))
        File.write!(Path.join(dir, page), "saved")
      end

      {:ok, view, _html} = live(admin_conn, @studio)

      assert view |> element("[data-role=publish]") |> render_click() =~
               "Visitors will see your changes now"

      refute File.exists?(Path.join(dir, "index.html"))
      refute File.exists?(Path.join(dir, "about/index.html"))
      refute File.exists?(Path.join(dir, "about/rules/index.html"))

      assert_receive {:bust_urls, urls}, 1_000
      assert Enum.all?(["/", "/about", "/conduct", "/privacy"], &(&1 in urls))
      assert has_element?(view, "[data-role=publish_status]", "Published")
    end

    test "a change that isn't saved doesn't reload the preview or mark the page unpublished", %{
      admin_conn: admin_conn
    } do
      {:ok, view, _html} = live(admin_conn, @studio)

      # a widget dropped where it can't go is refused
      render_hook(view, "Bonfire.UI.Common.Widgets:reorder", %{
        "parent_item" => "main",
        "source_item" => "no_such_widget",
        "target_order" => []
      })

      refute_push_event(view, "site_studio:reload", %{})
      refute has_element?(view, "[data-role=publish_status]", "Unpublished changes")
    end

    test "over a live connection, which skips the route's plug, only who can configure the instance gets in",
         %{
           admin: admin,
           admin_account: admin_account,
           me: me,
           account: account
         } do
      # the accounts as a request loads them (the setup's copies hold the admin flag from before it was set)
      assert {:ok, _} = live_plug(%{current_user: admin, current_account: reload(admin_account)})
      assert {:halt, _} = live_plug(%{current_user: me, current_account: reload(account)})
      assert {:halt, _} = live_plug(%{})
    end

    test "removing a homepage widget saves it, reloads the preview and marks the page unpublished",
         %{
           admin_conn: admin_conn
         } do
      {:ok, view, _html} = live(admin_conn, @studio)

      [id | _] =
        view
        |> render()
        |> Floki.parse_fragment!()
        |> Floki.find("#site_studio_homepage [data-role=widget_row]")
        |> Floki.attribute("data-widget-id")

      view
      |> element("#site_studio_homepage [data-role=widget_row][data-widget-id=#{id}] [data-role=open_modal]")
      |> render_click()

      view
      |> element("[data-role=widget_options] [data-role=remove_widget]")
      |> render_click()

      assert_push_event(view, "site_studio:reload", %{})
      assert has_element?(view, "[data-role=publish_status]", "Unpublished changes")
    end

    test "picking a header layout saves it and reloads the preview", %{admin_conn: admin_conn} do
      {:ok, view, _html} = live(admin_conn, @studio)

      view
      |> form("#site_studio_header_form", %{"ui" => %{"theme" => %{"guest_header" => "masthead"}}})
      |> render_change()

      assert_push_event(view, "site_studio:reload", %{})
      assert Bonfire.UI.Common.GuestBoardLive.header_layout() == "masthead"
      # and the Studio keeps showing the new choice
      assert has_element?(view, "input[name='ui[theme][guest_header]'][value=masthead][checked]")
    end
  end

  describe "the preview" do
    test "shows an admin the guest Home as visitors see it, instead of sending them to their dashboard",
         %{admin_conn: admin_conn} do
      admin_conn
      |> get_conn_render(@preview)
      |> assert_has("#guest-board #guest-home")
      |> assert_has("#guest-board-signin", text: "Sign in")
      # rendered as a guest: the root layout carries no user
      |> refute_has("html[data-user]")

      # and stays so once its live connection opens
      assert {:ok, view, _html} = live(admin_conn, @preview)
      assert has_element?(view, "#guest-board #guest-home")
      assert has_element?(view, "#guest-board-signin")
    end

    test "leaves out the people directory when visitors can't see it", %{
      admin_conn: admin_conn
    } do
      Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :users)

      admin_conn
      |> get_conn_render(@preview)
      |> assert_has("#guest-board-nav a[href='/about']")
      |> refute_has("#guest-board-nav a[href='/users']")
    end
  end

  describe "for visitors" do
    test "the announcement shows above the guest Home only, not when switched off, and an empty one shows nothing" do
      Process.put([:bonfire, :ui, :theme, :guest_announcement], "Repair café this Saturday")

      conn()
      |> get_conn_render("/")
      |> assert_has("[data-role=guest-announcement]", text: "Repair café this Saturday")

      conn()
      |> get_conn_render("/about")
      |> assert_has("#guest-board")
      |> refute_has("[data-role=guest-announcement]")

      # switched off, the line is kept but not shown
      Process.put([:bonfire, :ui, :theme, :guest_announcement_on], false)

      conn()
      |> get_conn_render("/")
      |> assert_has("#guest-board")
      |> refute_has("[data-role=guest-announcement]")

      Process.put([:bonfire, :ui, :theme, :guest_announcement_on], true)
      Process.put([:bonfire, :ui, :theme, :guest_announcement], "  ")

      conn()
      |> get_conn_render("/")
      |> assert_has("#guest-board")
      |> refute_has("[data-role=guest-announcement]")
    end

    test "the guest pages take the theme's font, set by the instance, instead of a hardcoded Inter" do
      Process.put([:bonfire, :ui, :font_family], "Luciole")

      assert conn() |> get("/") |> html_response(200) =~ ~s(--font-sans: "Luciole")

      conn()
      |> get_conn_render("/")
      |> assert_has("#guest-board.font-sans")
      |> refute_has("#guest-board[class*='font-inter']")
    end
  end

  describe "the header" do
    setup do
      Process.put([:bonfire | @links], [
        {"Repair café", "https://example.org/repair"},
        {"About us", "/about"}
      ])

      :ok
    end

    test "by default it stays minimal: the instance's links are in the menu" do
      conn()
      |> get_conn_render("/")
      |> assert_has("#guest-board header[data-header=minimal]")
      |> refute_has("#guest-board-links")
      |> assert_has(
        "#guest-board-nav [data-role=guest-board-menu-link] a[href='https://example.org/repair'][target=_blank]",
        text: "Repair café"
      )
      # a page of the instance opens in place
      |> assert_has("#guest-board-nav [data-role=guest-board-menu-link] a[href='/about']",
        text: "About us"
      )
      # and the fixed pages stay in the menu
      |> assert_has("#guest-board-nav a[href='/conduct']", text: "Code of conduct")
    end

    test "with the logo on the left, the links sit inline after the name, in their own labelled navigation" do
      Process.put([:bonfire, :ui, :theme, :guest_header], "logo_left")

      conn()
      |> get_conn_render("/")
      |> assert_has(
        "#guest-board header[data-header=logo_left] nav[aria-label='Site links'] #guest-board-links a[href='https://example.org/repair']"
      )
      # on a phone the inline row hides, and the ☰ menu keeps every link
      |> assert_has("#guest-board-header-nav[class*='max-md:hidden']")
      |> assert_has(
        "#guest-board-nav [data-role=guest-board-menu-link] a[href='https://example.org/repair']"
      )
    end

    test "a layout or corners saved as an atom still apply (saving turns a value into an existing atom)" do
      Process.put([:bonfire, :ui, :theme, :guest_header], :masthead)
      Process.put([:bonfire, :ui, :theme, :guest_corners], :round)

      conn()
      |> get_conn_render("/")
      |> assert_has("#guest-board header[data-header=masthead]")
      |> assert_has("#guest-board[data-corners=round]")
    end

    test "as a masthead, the links have their own row" do
      Process.put([:bonfire, :ui, :theme, :guest_header], "masthead")

      conn()
      |> get_conn_render("/")
      |> assert_has(
        "#guest-board header[data-header=masthead] #guest-board-links a[href='/about']"
      )
    end

    test "a link to the people directory shows only when visitors can see it" do
      Process.put([:bonfire, :ui, :theme, :guest_header], "logo_left")
      Process.put([:bonfire | @links], [{"Neighbours", "/users"}, {"About us", "/about"}])
      Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :users)

      conn()
      |> get_conn_render("/")
      |> assert_has("#guest-board-links a[href='/about']")
      |> refute_has("#guest-board a", text: "Neighbours")

      Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :guests)

      conn()
      |> get_conn_render("/")
      |> assert_has("#guest-board-links a[href='/users']", text: "Neighbours")
    end

    test "a stored link that isn't a safe address never reaches the page" do
      Process.put([:bonfire, :ui, :theme, :guest_header], "logo_left")
      Process.put([:bonfire | @links], [{"Bad", "javascript:alert(1)"}, {"About us", "/about"}])

      conn()
      |> get_conn_render("/")
      |> assert_has("#guest-board-links a[href='/about']")
      |> refute_has("#guest-board a", text: "Bad")
    end
  end

  describe "the Studio's announcement and words" do
    setup do
      restore_on_exit([
        [:ui, :theme, :instance_name],
        [:ui, :theme, :instance_tagline],
        [:ui, :theme, :instance_welcome, :description]
      ])
    end

    test "switching the announcement off stays off", %{admin_conn: admin_conn} do
      {:ok, view, _html} = live(admin_conn, @studio)

      view
      |> form("#site_studio_announcement_form", %{
        "ui" => %{"theme" => %{"guest_announcement_on" => "false"}}
      })
      |> render_change(%{"_target" => ["ui", "theme", "guest_announcement_on"]})

      assert_push_event(view, "site_studio:reload", %{})
      refute has_element?(view, "#site_studio_announcement_on[checked]")
      refute Bonfire.UI.Common.GuestBoardLive.announcement_on?()
    end

    test "switching the announcement on saves the line typed with it", %{admin_conn: admin_conn} do
      Bonfire.Common.Settings.put([:ui, :theme, :guest_announcement_on], false,
        scope: :instance,
        skip_boundary_check: true
      )

      {:ok, view, _html} = live(admin_conn, @studio)
      refute has_element?(view, "#site_studio_announcement_on[checked]")

      view
      |> form("#site_studio_announcement_form", %{
        "ui" => %{
          "theme" => %{
            "guest_announcement_on" => "true",
            "guest_announcement" => "Typed, not saved yet"
          }
        }
      })
      |> render_change(%{"_target" => ["ui", "theme", "guest_announcement_on"]})

      assert Bonfire.UI.Common.GuestBoardLive.announcement_on?()
      assert Bonfire.UI.Common.GuestBoardLive.announcement() == "Typed, not saved yet"
      assert has_element?(view, "#site_studio_announcement_on[checked]")
    end

    test "typing the announcement alone doesn't save it", %{admin_conn: admin_conn} do
      {:ok, view, _html} = live(admin_conn, @studio)

      view
      |> form("#site_studio_announcement_form", %{
        "ui" => %{"theme" => %{"guest_announcement" => "Half typed"}}
      })
      |> render_change(%{"_target" => ["ui", "theme", "guest_announcement"]})

      assert is_nil(Bonfire.UI.Common.GuestBoardLive.announcement())
    end

    test "the announcement is saved with its button, and the preview reloads", %{
      admin_conn: admin_conn
    } do
      {:ok, view, _html} = live(admin_conn, @studio)

      view
      |> form("#site_studio_announcement_form", %{
        "ui" => %{"theme" => %{"guest_announcement" => "Seed swap on Sunday"}}
      })
      |> render_submit()

      assert_push_event(view, "site_studio:reload", %{})
      assert Bonfire.UI.Common.GuestBoardLive.announcement() == "Seed swap on Sunday"
      assert has_element?(view, "#site_studio_announcement", "Seed swap on Sunday")
    end

    test "the name is saved with its button, and its field keeps the new name", %{
      admin_conn: admin_conn
    } do
      {:ok, view, _html} = live(admin_conn, @studio)

      view
      |> form("#site_studio_name_form", %{"ui" => %{"theme" => %{"instance_name" => "Riverside"}}})
      |> render_submit()

      assert_push_event(view, "site_studio:reload", %{})
      assert Bonfire.UI.Common.GuestBoardLive.instance_name() == "Riverside"
      assert has_element?(view, "#site_studio_name[value='Riverside']")
    end

    test "the homepage's headline and welcome text are saved with their button", %{
      admin_conn: admin_conn
    } do
      {:ok, view, _html} = live(admin_conn, @studio)

      view
      |> form("#site_studio_intro_form", %{
        "ui" => %{
          "theme" => %{
            "instance_tagline" => "Heat, trees, streets",
            "instance_welcome" => %{"description" => "Groups in Abbenay."}
          }
        }
      })
      |> render_submit()

      assert_push_event(view, "site_studio:reload", %{})
      assert Bonfire.Common.Config.get([:ui, :theme, :instance_tagline]) == "Heat, trees, streets"

      assert Bonfire.Common.Config.get([:ui, :theme, :instance_welcome, :description]) ==
               "Groups in Abbenay."

      # the fields keep what was saved, rather than the text they opened with
      assert has_element?(view, "#site_studio_tagline[value='Heat, trees, streets']")
      assert has_element?(view, "#site_studio_welcome", "Groups in Abbenay.")
    end
  end

  describe "the Studio's header links" do
    # these save the instance's links for real: start from one known link, and put back what was there
    setup do
      restore_on_exit([@links])

      Bonfire.Common.Settings.put(@links, [%{name: "Start", url: "https://example.org/start"}],
        scope: :instance,
        skip_boundary_check: true
      )

      :ok
    end

    defp stored_links,
      do:
        Bonfire.Common.Config.get(@links)
        |> Bonfire.UI.Common.WidgetCommunityLinksLive.normalize_links()

    test "save a page here or a web address, and refuse anything else", %{admin_conn: admin_conn} do
      {:ok, view, _html} = live(admin_conn, @studio)

      view |> element("#site_studio_links [data-role=add_link]") |> render_click()

      view
      |> form("#site_studio_links form", %{
        "links" => %{
          "0" => %{"name" => "About us", "url" => "/about"},
          "1" => %{"name" => "Newsletter", "url" => "https://example.org/news"}
        }
      })
      |> render_submit()

      assert_push_event(view, "site_studio:reload", %{})

      assert stored_links() == [
               {"About us", "/about"},
               {"Newsletter", "https://example.org/news"}
             ]

      # the editor saves on its own, so it tells the page itself
      assert has_element?(view, "[data-role=publish_status]", "Unpublished changes")

      view
      |> form("#site_studio_links form", %{
        "links" => %{"0" => %{"name" => "Bad", "url" => "/\\evil.com"}}
      })
      |> render_submit()

      # the component's flash shows on the page's next render
      assert render(view) =~ "a link must go to an address starting with http(s)://"

      assert stored_links() == [
               {"About us", "/about"},
               {"Newsletter", "https://example.org/news"}
             ]
    end

    test "stop at six", %{admin_conn: admin_conn} do
      Bonfire.Common.Settings.put(
        @links,
        for(i <- 1..6, do: %{name: "Link #{i}", url: "https://example.org/#{i}"}),
        scope: :instance,
        skip_boundary_check: true
      )

      {:ok, view, _html} = live(admin_conn, @studio)

      assert has_element?(view, "#site_studio_links-row-5")
      assert has_element?(view, "#site_studio_links [data-role=add_link][disabled]")

      # and the editor itself won't add a seventh, whatever asks
      view |> with_target("#site_studio_links") |> render_click("add_link", %{})
      refute has_element?(view, "#site_studio_links-row-6")
    end

    test "a save with more than six links is refused", %{admin_conn: admin_conn} do
      {:ok, view, _html} = live(admin_conn, @studio)

      # sent as a hand-made request would: the page only offers six rows
      view
      |> element("#site_studio_links form")
      |> render_submit(%{
        "links" =>
          Map.new(
            0..6,
            &{"#{&1}", %{"name" => "Link #{&1}", "url" => "https://example.org/#{&1}"}}
          )
      })

      assert render(view) =~ "can have at most 6 items"
      assert stored_links() == [{"Start", "https://example.org/start"}]
    end

    test "the Identity page's editor stops at the same six", %{admin_conn: admin_conn} do
      Bonfire.Common.Settings.put(
        @links,
        for(i <- 1..6, do: %{name: "Link #{i}", url: "https://example.org/#{i}"}),
        scope: :instance,
        skip_boundary_check: true
      )

      {:ok, view, _html} = live(admin_conn, "/settings/instance/identity")

      editor =
        Bonfire.UI.Common.DeclaredSettingLive.dom_id(Bonfire.Common.Config.keys_tree(@links))

      assert has_element?(view, "##{editor} [data-role=add_link][disabled]")
    end
  end

  describe "the banner and icon forms" do
    # an image with EXIF and no location: under the default check (`:any`) any metadata sends an image to be re-encoded, but the instance's own banner and icon only refuse a location
    @exif_image Path.expand("../../../bonfire_files/test/fixtures/tn_150.jpg", __DIR__)

    for {form, name, field} <- [
          {"[data-scope=upload_banner_form]", "banner", :banner},
          {"[data-id=upload_icon]", "icon", :icon}
        ] do
      test "the #{name} keeps the EXIF of an image with no location", %{
        admin_conn: admin_conn,
        admin: admin
      } do
        on_exit(fn -> File.rm_rf!("data/uploads/#{admin.id}") end)
        # the upload is saved as the instance's image, which every page after this test would show
        restore_on_exit([[:ui, :theme, :instance_image], [:ui, :theme, :instance_icon]])

        {:ok, view, _html} = live(admin_conn, @studio)

        input =
          file_input(view, unquote(form), unquote(field), [
            %{
              last_modified: 1_594_171_879_000,
              name: "image.jpg",
              content: File.read!(@exif_image),
              type: "image/jpeg"
            }
          ])

        render_upload(input, "image.jpg")

        stored =
          Path.wildcard("data/uploads/#{admin.id}/**/*") |> Enum.filter(&File.regular?/1)

        assert stored != []
        assert Enum.any?(stored, &String.contains?(File.read!(&1), "Exif\0\0"))
      end
    end
  end
end
