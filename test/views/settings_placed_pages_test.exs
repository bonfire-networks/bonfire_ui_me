defmodule Bonfire.UI.Me.SettingsPlacedPagesTest do
  @moduledoc "Settings sit on the page of their feature or task, at the scopes they may be stored at, instead of only on their extension's page."
  use Bonfire.UI.Me.ConnCase, async: true
  @moduletag :ui

  @both [
    {"events", "Default event preset"},
    {"events", "Who can invite people"},
    {"events", "Events near me"},
    {"groups", "Groups page opens on"},
    {"location", "Measurement Units"},
    {"location", "Map style"},
    {"translation", "DeepL API Key"},
    {"translation", "LibreTranslate URL"},
    {"translation", "LibreTranslate API Key"},
    {"weather", "Pirate Weather API Key"},
    {"interface", "Settings shown in search results"}
  ]

  setup do
    {:ok, account: fake_account!()}
  end

  defp assert_rows(conn, scope, rows) do
    for {page, rows} <- Enum.group_by(rows, &elem(&1, 0), &elem(&1, 1)) do
      session = conn |> visit("/settings/#{scope}/#{page}") |> wait_async()
      for row <- rows, do: assert_has(session, "[data-role=generated_settings]", text: row)
    end
  end

  test "a member's pages", %{account: account} do
    conn = conn(user: fake_user!(account), account: account)

    assert_rows(
      conn,
      :user,
      @both ++ [{"groups", "Fold group headers"}, {"location", "Location"}]
    )

    conn
    |> visit("/settings/user/events")
    |> refute_has("[data-role=generated_settings]", text: "Event publishing")
  end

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
      @both ++ [{"events", "Event publishing"}, {"groups", "Who can create groups"}]
    )

    conn
    |> visit("/settings/instance/location")
    |> refute_has("[data-role=generated_settings]", text: "Set your location")
  end

  test "each feature has its own page under Features", %{account: account} do
    session =
      conn(user: fake_admin!(account), account: account) |> visit("/settings/instance/events")

    for name <- ["Groups", "Pinned groups", "Events", "Location", "Weather", "Translation"] do
      assert_has(session, "[data-role=settings_pages_of_heading] a", text: name, exact: true)
    end

    refute_has(session, "[data-role=generated_settings]", text: "Groups page opens on")
  end
end
