defmodule Bonfire.UI.Me.RemoteMediaSettingsTest do
  @moduledoc "The remote media knobs on the instance Files & media page: the `:values` row of `Bonfire.Files.RemoteMediaPresets` renders as the Level 3 block of the calm-empowerment pattern."
  # not async: a save mirrors the instance setting into the global Application env
  use Bonfire.UI.Me.ConnCase, async: false
  @moduletag :ui

  alias Bonfire.Common.Config
  alias Bonfire.Common.Settings
  alias Bonfire.Files.RemoteMediaPresets
  alias Bonfire.UI.Common.DeclaredSettingLive

  @path "/settings/instance/media"
  @details "[data-role=calm_advanced]"
  @prefix "#{RemoteMediaPresets}[values]"

  setup do
    account = fake_account!()
    admin = fake_admin!(account)

    # saves are mirrored into the global Application env, which the sandbox doesn't roll back: cleared before and after, under the module's own app
    [otp_app | _] = Config.keys_tree(RemoteMediaPresets)

    clear = fn ->
      Config.delete([RemoteMediaPresets, :preset], otp_app)
      Config.delete([RemoteMediaPresets, :values], otp_app)
    end

    clear.()
    on_exit(clear)

    {:ok, conn: conn(user: admin, account: account), account: account}
  end

  defp field(knob), do: "#{@prefix}[#{knob}]"
  defp select_of(knob), do: "#{@details} select[name='#{field(knob)}']"

  defp store_values(values),
    do:
      Settings.put([RemoteMediaPresets, :values], values,
        scope: :instance,
        skip_boundary_check: true
      )

  describe "an admin on the media page" do
    test "sees the knobs block with a row for every knob", %{conn: conn} do
      session =
        conn
        |> visit(@path)
        |> wait_async()
        |> assert_has(@details)

      for knob <- RemoteMediaPresets.knobs() do
        assert_has(session, "#{@details} [name='#{field(knob)}']")
      end

      assert_has(session, "#{@details} [data-role=calm_knob_row]",
        count: length(RemoteMediaPresets.knobs())
      )
    end

    test "sees a number input for a max size and selects for the others", %{conn: conn} do
      conn
      |> visit(@path)
      |> wait_async()
      |> assert_has(
        "#{@details} input[type=number][min='1'][step='1'][name='#{field(:max_size_image)}']"
      )
      |> assert_has("#{@details} [title='max_size_video']", text: "Largest file, videos")
      |> refute_has("#{@details} [title='max_size_video']", text: "(MB)")
      # the unit after the input, as on a declared number row
      |> assert_has("#{@details} span.w-6", text: "MB")
      |> assert_has(select_of(:direct_image))
      |> assert_has(select_of(:fallback_image))
    end

    test "sees the default preset's values selected, and a stored one over them", %{conn: conn} do
      store_values(%{public_video: :origin})

      conn
      |> visit(@path)
      |> wait_async()
      |> assert_has(select_of(:direct_image) <> " option[selected][value=local_cache]")
      |> assert_has(select_of(:public_video) <> " option[selected][value=origin]")
    end

    test "changing a knob stores it and switches the preset to custom", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)
      render_async(view)

      view
      |> element("#{@details} form")
      |> render_change(%{
        "#{RemoteMediaPresets}" => %{
          "values" => %{"public_image" => "origin"},
          "preset" => "custom"
        }
      })

      assert RemoteMediaPresets.current_overrides()[:public_image] == :origin
      assert RemoteMediaPresets.current_preset() == :custom
    end
  end

  describe "the preset row" do
    test "offers custom, and shows it selected after a custom edit", %{conn: conn} do
      store_values(%{public_image: :origin})

      assert {:ok, _} =
               Settings.put([RemoteMediaPresets, :preset], "custom",
                 scope: :instance,
                 skip_boundary_check: true
               )

      conn
      |> visit(@path)
      |> wait_async()
      # radios, as its option labels are long (`DeclaredSettingLive.enum_widget/1`)
      |> assert_has("input[type=radio][value=custom][checked]")
    end
  end

  describe "a viewer who may not change the setting" do
    test "gets the values without a control" do
      keys = Config.keys_tree([RemoteMediaPresets, :values])

      html =
        render_component(&DeclaredSettingLive.render/1, %{
          keys: keys,
          declaration: [name: "Remote media, per kind", type: :map],
          scope: :instance,
          read_only: true,
          highlight: nil,
          __context__: %{}
        })

      assert html =~ "calm_advanced"
      assert html =~ "direct_image"
      refute html =~ "<select"
      refute html =~ "<input type=\"number\""
    end

    # in an account of their own: a user of the admin's account passes as an admin (`Settings.can_configure_instance?/1` asks the account)
    test "a plain user gets no block" do
      account = fake_account!()

      conn(user: fake_user!(account), account: account)
      |> visit(@path)
      |> wait_async()
      |> refute_has(
        "form[data-scope='#{DeclaredSettingLive.dom_id([:bonfire_files, :max_upload_size])}']"
      )
      |> refute_has(@details)
    end

    test "a plain user can't open the page, and a save they send is refused" do
      account = fake_account!()
      user = fake_user!(account)

      assert {:error, {:redirect, %{to: "/error/unauthorized"}}} =
               live(conn(user: user, account: account), @path)

      # what the form posts, as `Bonfire.Common.Settings:set` hands it to `Settings.set/2`
      assert {:error, _} =
               Settings.set(
                 %{
                   "#{RemoteMediaPresets}" => %{"values" => %{"public_image" => "local_cache"}},
                   "scope" => "instance"
                 },
                 current_user: user,
                 current_account: account
               )

      assert RemoteMediaPresets.current_overrides()[:public_image] == nil
    end
  end

  describe "row labels" do
    test "name the scope and the kind, with the knob name in the tooltip", %{conn: conn} do
      session = conn |> visit(@path) |> wait_async()

      for {knob, label} <- [
            direct_image: "Direct messages, images",
            non_public_document: "Non-public posts, documents",
            public_video: "Public posts, videos",
            public_audio: "Public posts, audio"
          ] do
        assert_has(session, "#{@details} [data-role=calm_knob_row][title='#{knob}']", text: label)
      end
    end
  end

  describe "a media service option on a private row" do
    test "is shown with a note that a media service only takes public media", %{conn: conn} do
      store_values(%{direct_image: :fasp_cache, public_image: :fasp_cache})

      conn
      |> visit(@path)
      |> wait_async()
      |> assert_has("#{@details} [title='direct_image']",
        text: "Kept here: a media service only takes public media"
      )
      |> refute_has("#{@details} [title='public_image']",
        text: "Kept here: a media service only takes public media"
      )
      |> refute_has("#{@details} [title='direct_video']",
        text: "Kept here: a media service only takes public media"
      )
    end
  end

  describe "widget/2" do
    test "gives the knobs block to a :values row under a Calm module, and the type's widget otherwise" do
      assert DeclaredSettingLive.widget([:bonfire_files, RemoteMediaPresets, :values], :map) ==
               :calm_knobs

      assert DeclaredSettingLive.widget([:bonfire_files, RemoteMediaPresets, :preset], :map) ==
               nil

      assert DeclaredSettingLive.widget([:bonfire_files, Bonfire.Files, :values], :map) == nil
      assert DeclaredSettingLive.widget([:bonfire_files, :max_upload_size], :integer) == :number
    end
  end
end
