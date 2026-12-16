defmodule Bonfire.UI.Me.ProfileItemRowTest do
  @moduledoc "The `:widget_row` form of `ProfileItemLive`, which widgets and the circle page draw people with."
  use Bonfire.UI.Me.ConnCase, async: true

  import Phoenix.LiveViewTest
  alias Bonfire.UI.Me.ProfileItemLive

  defp row(profile, props \\ []) do
    render_component(
      &ProfileItemLive.render/1,
      [
        profile: Map.put(profile, :id, "ana"),
        character: %{username: "ana"},
        showing_within: :widget_row,
        parent_id: "test",
        __context__: %{}
      ] ++ props
    )
    |> Floki.parse_document!()
  end

  defp text(doc, selector), do: doc |> Floki.find(selector) |> Floki.text() |> String.trim()

  test "shows the name and handle, and the username for someone without a name" do
    doc = row(%{name: "Ana Reis"})
    assert text(doc, "[data-id=profile_name]") == "Ana Reis"
    assert Floki.text(doc) =~ "@ana"

    assert text(row(%{name: nil}), "[data-id=profile_name]") == "ana"
  end

  test "shows the bio as plain text, only when asked to and when there is one" do
    profile = %{name: "Ana Reis", summary: "<p>Baker in <b>Turin</b></p>"}

    assert text(row(profile, show_summary: true), "p") == "Baker in Turin"
    assert Floki.find(row(profile), "p") == []
    assert Floki.find(row(%{profile | summary: " "}, show_summary: true), "p") == []
    assert Floki.find(row(%{profile | summary: nil}, show_summary: true), "p") == []
  end
end
