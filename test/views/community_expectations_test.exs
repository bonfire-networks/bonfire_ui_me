defmodule Bonfire.Web.Views.CommunityExpectationsTest do
  use Bonfire.UI.Me.ConnCase, async: false

  doctest Bonfire.UI.Me.SettingsViewsLive.InstanceSummaryLive

  # the tests check the static render (`get_conn_render`): a guest has no LiveView socket, and `visit` would connect one

  test "about shows the defaults as rows, five first and the rest behind Show all" do
    conn()
    |> get_conn_render("/about")
    |> assert_has("#community-settings h2", text: "How this community works")
    # what a visitor asks first: how to join, then what they can read without an account
    |> assert_has("#community-settings [data-role=settings-rows] > li:first-child",
      text: "Joining"
    )
    |> assert_has("#community-settings #community-guest-access",
      text: "Public posts are readable"
    )
    |> assert_has("#community-settings #community-post-audience")
    |> assert_has("#community-settings #community-report-forwarding")
    |> assert_has("#community-settings #community-interface-language")
    # the toggle is a checkbox and label, so it works on static guest pages
    |> assert_has("#community-settings input#community-settings-all[type=checkbox]")
    |> assert_has("#community-settings label[for=community-settings-all]", text: "Show all")
    # one list, in a visitor's words rather than the settings' negated ones
    |> refute_has("#community-expectations details")
    |> refute_has("#community-expectations", text: "DO NOT")
    |> refute_has("#community-expectations", text: "Customise the look and feel")
  end

  test "About's rows say how the community connects and whether it shows up in search" do
    summary = Bonfire.UI.Me.SettingsViewsLive.InstanceSummaryLive
    Repatch.patch(summary, :federation_mode, [mode: :shared], fn -> true end)
    Process.put([:bonfire_search, Bonfire.Search.Indexer, :modularity], :disabled)

    conn()
    |> get_conn_render("/about")
    |> assert_has("#community-federation", text: "The whole fediverse")
    |> assert_has("#community-indexing")
  end

  test "Archipelago lists the allowed communities in the Connects to row" do
    summary = Bonfire.UI.Me.SettingsViewsLive.InstanceSummaryLive
    Repatch.patch(summary, :federation_mode, [mode: :shared], fn -> :allowlist_only end)

    Repatch.patch(summary, :instance_allowlist, [mode: :shared], fn ->
      {[%{subject: %{named: %{name: "community.example.org"}}}], 1}
    end)

    conn()
    |> get_conn_render("/about")
    |> assert_has(
      "#community-federation #community-allowlist a[href='https://community.example.org'][target='_blank']",
      text: "community.example.org"
    )
  end

  test "Archipelago says so when no communities are allowed yet" do
    summary = Bonfire.UI.Me.SettingsViewsLive.InstanceSummaryLive
    Repatch.patch(summary, :federation_mode, [mode: :shared], fn -> :allowlist_only end)
    Repatch.patch(summary, :instance_allowlist, [mode: :shared], fn -> {[], 0} end)

    conn()
    |> get_conn_render("/about")
    |> assert_has("#community-federation", text: "No communities yet")
    |> refute_has("#community-allowlist")
  end

  test "directory visibility uses the existing setting option" do
    Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :guests)

    conn()
    |> get_conn_render("/about")
    |> assert_has("#community-directory", text: "Anyone")
  end

  test "a member list shown to nobody reads as such" do
    Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :nobody)

    conn()
    |> get_conn_render("/about")
    |> assert_has("#community-directory", text: "Nobody")
  end

  test "privacy and safety defaults read as what a visitor would see" do
    Process.put([:bonfire_me, Bonfire.Me.Users, :undiscoverable], true)
    Process.put([:bonfire_search, Bonfire.Search.Indexer, :modularity], :disabled)
    Process.put([:bonfire_social, Bonfire.Social.Flags, :forward_by_default], true)
    Process.put([:bonfire_ui_social, Bonfire.UI.Social.Activity.MediaLive, :hide], true)

    conn()
    |> get_conn_render("/about")
    # undiscoverable and an off indexer both read as Hidden, not as a double negative
    |> assert_has("#community-discoverability", text: "Hidden")
    |> assert_has("#community-indexing", text: "Hidden")
    |> assert_has("#community-report-forwarding", text: "Also sent to their server")
    |> assert_has("#community-media", text: "Blurred")
  end

  test "remote reports and media read as the default when those settings are off" do
    Process.put([:bonfire_social, Bonfire.Social.Flags, :forward_by_default], false)
    Process.put([:bonfire_ui_social, Bonfire.UI.Social.Activity.MediaLive, :hide], false)

    conn()
    |> get_conn_render("/about")
    |> assert_has("#community-report-forwarding", text: "Stay with our moderators")
    |> assert_has("#community-media", text: "Not blurred")
  end
end
