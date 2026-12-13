defmodule Bonfire.UI.Me.SettingsTrendingPageTest do
  @moduledoc """
  The trending topics settings, declared where bonfire_tag reads them (`Bonfire.Tag.Web.WidgetTagsLive`), are edited on a generated page under "Content", which Behaviours links to instead of its own rows.
  """
  use Bonfire.UI.Me.ConnCase, async: true
  @moduletag :ui

  defp configured(key), do: Bonfire.Common.Config.get([:ui, :show_trending_tags, key])

  setup do
    account = fake_account!()
    {:ok, conn: conn(user: fake_user!(account), account: account)}
  end

  test "a member's trending page shows the three rows, the numbers showing the configured values",
       %{
         conn: conn
       } do
    conn
    |> visit("/settings/user/trending")
    |> assert_has(
      "[data-role=generated_settings] ##{setting_row_id([:ui, :show_trending_tags, :disabled])}"
    )
    |> assert_has(
      "##{setting_row_id([:ui, :show_trending_tags, :for_last_x_days])}[placeholder='#{configured(:for_last_x_days)}']"
    )
    |> assert_has(
      "##{setting_row_id([:ui, :show_trending_tags, :limit])}[placeholder='#{configured(:limit)}']"
    )
  end

  test "Behaviours links to the trending page instead of showing the rows", %{conn: conn} do
    conn
    |> visit("/settings/user/preferences")
    |> assert_has("a[href='/settings/user/trending']")
    |> refute_has("##{setting_row_id([:ui, :show_trending_tags, :limit])}")
  end
end
