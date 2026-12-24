defmodule Bonfire.UI.Me.SettingsPlacedPagesTest do
  @moduledoc "Settings sit on the page of their feature or task, at the scopes they may be stored at, instead of only on their extension's page."
  use Bonfire.UI.Me.ConnCase, async: true
  @moduletag :ui

  # `{extension, page, row}`: a flavour without the extension has no such row
  @both [
    {:bonfire_gatherings, "events", "Default event preset"},
    {:bonfire_gatherings, "events", "Who can invite people"},
    {:bonfire_gatherings, "events", "Events near me"},
    {:bonfire_ui_groups, "groups", "Groups page opens on"},
    {:bonfire_geolocate, "location", "Measurement Units"},
    {:bonfire_geolocate, "location", "Map style"},
    {:bonfire_translation, "translation", "DeepL API Key"},
    {:bonfire_translation, "translation", "LibreTranslate URL"},
    {:bonfire_translation, "translation", "LibreTranslate API Key"},
    {:bonfire_geolocate, "weather", "Pirate Weather API Key"},
    {:bonfire_ui_me, "interface", "Settings shown in search results"}
  ]

  setup do
    {:ok, account: fake_account!()}
  end

  defp installed(list),
    do: Enum.filter(list, &Bonfire.Common.Extend.extension_enabled?(elem(&1, 0)))

  defp assert_rows(conn, scope, rows) do
    for {page, rows} <- rows |> installed() |> Enum.group_by(&elem(&1, 1), &elem(&1, 2)) do
      session = conn |> visit("/settings/#{scope}/#{page}") |> wait_async()
      for row <- rows, do: assert_has(session, "[data-role=generated_settings]", text: row)
    end
  end

  test "a member's pages", %{account: account} do
    conn = conn(user: fake_user!(account), account: account)

    assert_rows(
      conn,
      :user,
      @both ++
        [
          {:bonfire_ui_groups, "groups", "Fold group headers"},
          {:bonfire_geolocate, "location", "Location"}
        ]
    )

    conn
    |> visit("/settings/user/events")
    |> refute_has("[data-role=generated_settings]", text: "Event publishing")
  end

  if !Bonfire.Common.Extend.extension_enabled?(:bonfire_gatherings),
    do: @tag(skip: "the setting is in `bonfire_gatherings`")

  test "who can invite people shows its default selected when nobody has set it", %{
    account: account
  } do
    conn(user: fake_user!(account), account: account)
    |> visit("/settings/user/events")
    |> wait_async()
    |> assert_has("input[type=radio][value=one_level][checked]")
  end

  test "remote media shows its default selected when nobody has set it", %{account: account} do
    conn(user: fake_admin!(account), account: account)
    |> visit("/settings/instance/media")
    |> wait_async()
    |> assert_has("input[type=radio][name*='RemoteMediaPresets'][value=default][checked]")
  end

  # a key folds like the other text rows, and says only whether it is set
  test "an API key is a folded row with its name and whether it is set", %{account: account} do
    conn(user: fake_user!(account), account: account)
    |> visit("/settings/user/translation")
    |> wait_async()
    |> assert_has("details[data-role=settings_drill]:not([open]) summary", text: "DeepL API Key")
    |> assert_has("details[data-role=settings_drill] label.sr-only", text: "DeepL API Key")
  end

  test "an extension page the sidebar links to has no second heading", %{account: account} do
    conn(user: fake_user!(account), account: account)
    |> visit("/settings/user/bonfire_notify")
    |> wait_async()
    |> assert_has("[data-role=page_title]", text: "Notifications")
    |> refute_has("[data-tip='Extension info & source code']")
  end

  test "the instance's pages, with no location of its own", %{account: account} do
    conn = conn(user: fake_admin!(account), account: account)

    assert_rows(
      conn,
      :instance,
      @both ++
        [
          {:bonfire_gatherings, "events", "Event publishing"},
          {:bonfire_classify, "groups", "Who can create groups"}
        ]
    )

    conn
    |> visit("/settings/instance/location")
    |> refute_has("[data-role=generated_settings]", text: "Set your location")
  end

  test "each feature has its own page under Features", %{account: account} do
    session =
      conn(user: fake_admin!(account), account: account) |> visit("/settings/instance/location")

    for {_extension, name} <-
          installed([
            {:bonfire_classify, "Groups"},
            {:bonfire_ui_groups, "Pinned groups"},
            {:bonfire_gatherings, "Events"},
            {:bonfire_geolocate, "Location"},
            {:bonfire_geolocate, "Weather"},
            {:bonfire_translation, "Translation"}
          ]) do
      assert_has(session, "[data-role=settings_pages_of_heading] a", text: name, exact: true)
    end

    refute_has(session, "[data-role=generated_settings]", text: "Groups page opens on")
  end
end
