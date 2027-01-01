defmodule Bonfire.UI.Me.InstanceSetupLookTest do
  @moduledoc "The top of the first page of setting up an instance (`/settings/instance/setup`): its colour, banner and icon."
  use Bonfire.UI.Me.ConnCase, async: false

  alias Bonfire.Common.Config
  alias Bonfire.Common.Settings

  @page "/settings/instance/setup"
  @accent [:ui, :theme, :accent]
  @banner [:ui, :theme, :instance_image]
  @icon [:ui, :theme, :instance_icon]
  @photo Path.expand("../../../bonfire_files/test/fixtures/tn_150.jpg", __DIR__)

  setup do
    # with all that Continue saves
    restore_instance_settings_on_exit([
      @accent,
      @banner,
      @icon,
      [:ui, :instance_setup, :done],
      [:ui, :instance_setup, :saved],
      [:ui, :theme, :instance_name],
      [Bonfire.Common.Localise.Cldr, :default_locale],
      [:invite_only],
      [:activity_pub, :instance, :federating]
    ])

    account = fake_account!()
    admin = fake_admin!(account)
    on_exit(fn -> File.rm_rf!("data/uploads/#{admin.id}") end)

    {:ok, conn: conn(user: admin, account: account)}
  end

  defp open(conn) do
    {:ok, view, _html} = live(conn, @page)
    view
  end

  defp stored(keys), do: Settings.get(keys, nil, scope: :instance)

  defp choose_image(view, form, field) do
    view
    |> file_input(form, field, [
      %{name: "oak.jpg", content: File.read!(@photo), type: "image/jpeg"}
    ])
    |> render_upload("oak.jpg")
  end

  defp pick_colour(view, accent) do
    view |> form("#instance_setup_accent_form", ui: %{theme: %{accent: accent}}) |> render_change()
  end

  defp press_continue(view) do
    choices = %{name: "Oak Street"}
    view |> form("#instance_setup_form", setup: choices) |> render_change()
    view |> form("#instance_setup_form", setup: choices) |> render_submit()
  end

  defp press_skip(view), do: view |> element("#instance_setup_skip") |> render_click()

  test "a member can't open it" do
    account = fake_account!()
    conn = conn(user: fake_user!(account), account: account)

    assert conn |> get(@page) |> redirected_to()
  end

  test "a picked colour is saved right away and tints the page", %{conn: conn} do
    view = open(conn)
    pick_colour(view, "moss")

    assert to_string(stored(@accent)) == "moss"
    assert has_element?(view, "#instance_setup[data-accent=moss]")
  end

  test "a chosen banner is saved, and stays on the card when a colour is picked next", %{conn: conn} do
    before = Config.get(@banner)
    view = open(conn)

    choose_image(view, "[data-scope=upload_banner_form]", :banner)

    saved = stored(@banner)
    assert is_binary(saved) and saved != before
    assert view |> element("[data-id=upload_banner]") |> render() =~ Path.basename(saved)

    pick_colour(view, "plum")
    assert view |> element("[data-id=upload_banner]") |> render() =~ Path.basename(saved)
  end

  test "a chosen icon is saved, and stays on the card when a colour is picked next", %{conn: conn} do
    before = Config.get(@icon)
    view = open(conn)

    choose_image(view, "[data-id=upload_icon]", :icon)

    saved = stored(@icon)
    assert is_binary(saved) and saved != before
    assert view |> element("[data-id=preview_icon]") |> render() =~ Path.basename(saved)

    pick_colour(view, "plum")
    assert view |> element("[data-id=preview_icon]") |> render() =~ Path.basename(saved)
  end

  test "visitors get a picked colour or image right away, without waiting for Continue", %{conn: conn} do
    for pick <- [
          &pick_colour(&1, "moss"),
          &choose_image(&1, "[data-scope=upload_banner_form]", :banner),
          &choose_image(&1, "[data-id=upload_icon]", :icon)
        ] do
      saved_page = save_guest_homepage()
      view = open(conn)
      assert File.exists?(saved_page)

      pick.(view)
      refute File.exists?(saved_page)
    end
  end

  test "Continue and Skip wait for an image that is still uploading, and work once it is there", %{conn: conn} do
    for {form, field, saved, leave} <- [
          {"[data-scope=upload_banner_form]", :banner, @banner, &press_continue/1},
          {"[data-id=upload_icon]", :icon, @icon, &press_skip/1}
        ] do
      before = Config.get(saved)
      view = open(conn)

      image = file_input(view, form, field, [%{name: "oak.jpg", content: File.read!(@photo), type: "image/jpeg"}])
      view |> form(form) |> render_change(image)
      render_upload(image, "oak.jpg", 50)

      assert has_element?(view, "#instance_setup_continue[aria-disabled=true]", "Uploading")
      assert has_element?(view, "#instance_setup_skip[aria-disabled=true]")

      press_skip(view)
      press_continue(view)
      # still on the page, with nothing saved
      assert has_element?(view, "#instance_setup_name[value='Oak Street']")
      refute Config.get([:ui, :instance_setup, :done])

      # a colour can be picked meanwhile
      pick_colour(view, "plum")

      render_upload(image, "oak.jpg", 50)
      assert has_element?(view, "#instance_setup_continue[aria-disabled=false]", "Continue")
      assert Config.get(saved) != before

      leave.(view)
      assert_redirect(view)
      Config.put([:ui, :instance_setup, :done], nil)
    end
  end

  # sent in the form as well, as the browser does before it uploads
  defp pick_images(view, form, field, names) do
    photo = File.read!(@photo)

    images =
      file_input(view, form, field, for(name <- names, do: %{name: name, content: photo, type: "image/jpeg"}))

    view |> form(form) |> render_change(images)
    images
  end

  test "an upload that stops part way says so and lets go of Continue and Skip, and can be tried again", %{conn: conn} do
    for {form, field, saved} <- [
          {"[data-scope=upload_banner_form]", :banner, @banner},
          {"[data-id=upload_icon]", :icon, @icon}
        ] do
      before = Config.get(saved)
      view = open(conn)

      image = pick_images(view, form, field, ["oak.jpg"])
      render_upload(image, "oak.jpg", 50)
      assert has_element?(view, "#instance_setup_continue[aria-disabled=true]", "Uploading")

      # as when the rest doesn't arrive in time
      %{"oak.jpg" => channel} = Phoenix.LiveViewTest.UploadClient.channel_pids(image)
      ref = Process.monitor(channel)
      send(channel, :chunk_timeout)
      assert_receive {:DOWN, ^ref, :process, ^channel, _}

      # once for the page to see the upload is gone, and once for what it is then told
      render(view)
      assert render(view) =~ "Your image could not be uploaded"
      assert has_element?(view, "#instance_setup_continue[aria-disabled=false]", "Continue")
      assert has_element?(view, "#instance_setup_skip[aria-disabled=false]")
      assert Config.get(saved) == before

      view |> pick_images(form, field, ["oak2.jpg"]) |> render_upload("oak2.jpg")
      assert Config.get(saved) != before
      assert has_element?(view, "#instance_setup_continue[aria-disabled=false]", "Continue")
    end
  end

  test "of two images dropped at once the first is used, with a message, and Continue and Skip work once it is there", %{conn: conn} do
    for {form, field, saved, leave} <- [
          {"[data-scope=upload_banner_form]", :banner, @banner, &press_continue/1},
          {"[data-id=upload_icon]", :icon, @icon, &press_skip/1}
        ] do
      before = Config.get(saved)
      view = open(conn)

      images = pick_images(view, form, field, ["oak.jpg", "elm.jpg"])
      assert render(view) =~ "Only one image can be used here"
      assert has_element?(view, "#instance_setup_continue[aria-disabled=true]", "Uploading")

      # the browser only sends the files the page still has
      [first, second] = images.entries
      assert has_element?(view, "#{form} input[type=file][data-phx-active-refs='#{first["ref"]}']")
      refute has_element?(view, "#{form} input[type=file][data-phx-active-refs*='#{second["ref"]}']")
      render_upload(%{images | entries: [first]}, "oak.jpg")

      assert Config.get(saved) != before
      assert has_element?(view, "#instance_setup_continue[aria-disabled=false]", "Continue")
      assert has_element?(view, "#instance_setup_skip[aria-disabled=false]")
      refute render(view) =~ "could not be uploaded"

      leave.(view)
      assert_redirect(view)
      Config.put([:ui, :instance_setup, :done], nil)
    end
  end

  test "picking another image while one is still uploading is no failure", %{conn: conn} do
    before = Config.get(@banner)
    view = open(conn)
    form = "[data-scope=upload_banner_form]"

    view |> pick_images(form, :banner, ["oak.jpg"]) |> render_upload("oak.jpg", 50)
    image = pick_images(view, form, :banner, ["elm.jpg"])
    assert has_element?(view, "#instance_setup_continue[aria-disabled=true]", "Uploading")

    render_upload(image, "elm.jpg")
    assert Config.get(@banner) != before
    assert has_element?(view, "#instance_setup_continue[aria-disabled=false]", "Continue")
    refute render(view) =~ "could not be uploaded"
  end

  test "a file that isn't an image is refused, with a message", %{conn: conn} do
    before = Enum.map([@banner, @icon], &Config.get/1)
    view = open(conn)

    for {form, field} <- [{"[data-scope=upload_banner_form]", :banner}, {"[data-id=upload_icon]", :icon}] do
      input =
        file_input(view, form, field, [
          %{name: "notes.txt", content: "hello", type: "text/plain"}
        ])

      assert {:error, [[_ref, :not_accepted]]} = render_upload(input, "notes.txt")
      view |> element(form) |> render_change()
      assert has_element?(view, "#{form} [role=alert]")
      # nothing to wait for
      assert has_element?(view, "#instance_setup_continue[aria-disabled=false]")
    end

    # the page draws them again, with the refused files still there
    pick_colour(view, "moss")
    assert has_element?(view, "#instance_setup[data-accent=moss]")

    assert Enum.map([@banner, @icon], &Config.get/1) == before
  end

  test "picking a colour keeps what is filled in", %{conn: conn} do
    before = Config.get([:ui, :theme, :instance_name])
    view = open(conn)

    view
    |> form("#instance_setup_form", setup: %{name: "Oak Street", language: "es", invite_only: "false"})
    |> render_change()

    pick_colour(view, "moss")

    assert has_element?(view, "#instance_setup_name[value='Oak Street']")
    assert has_element?(view, "option[value=es][selected]")
    assert has_element?(view, "input[name='setup[invite_only]'][value=false][checked]")
    assert Config.get([:ui, :theme, :instance_name]) == before
  end

  test "a picked colour stays when the rest is skipped", %{conn: conn} do
    view = open(conn)
    pick_colour(view, "moss")
    view |> element("#instance_setup_skip") |> render_click()

    assert_redirect(view, "/")
    assert to_string(stored(@accent)) == "moss"
  end
end
