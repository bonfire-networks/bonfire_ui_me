defmodule Bonfire.UI.Me.InstanceSetupPagesLive do
  @moduledoc """
  The second page of setting up a new instance (`/settings/instance/setup/pages`), between `Bonfire.UI.Me.InstanceSetupLive` and `Bonfire.UI.Me.InstanceSetupInviteLive`: the widgets of the homepage visitors see and of the dashboard members start with, and a preview of either, which takes the list's place.

  The flavour's own choice is already in place, so everything is optional. Changes are saved as they are made, by the events of `Bonfire.UI.Common.Widgets.LiveHandler`, at instance scope. The full editors are Site design (homepage) and the instance's dashboard settings.

  The preview frames the pages themselves (`Bonfire.UI.Me.SiteStudioHomePreviewLive`, `Bonfire.UI.Me.InstanceDashboardPreviewLive`), loaded each time it is switched on, so it always has the latest changes.

  Which page and whether it's previewed are in the address too (`current_path/1`), as a phone that goes to another app and back often reconnects, which mounts the page anew.
  """
  use Bonfire.UI.Common.Web, :surface_live_view

  on_mount {LivePlugs,
            [
              Bonfire.UI.Me.LivePlugs.LoadCurrentUser,
              Bonfire.UI.Me.LivePlugs.InstanceConfigureRequired
            ]}

  @path "/settings/instance/setup/pages"

  def mount(params, _session, socket) do
    {:ok,
     socket
     |> assign(
       page_title: l("What people see first"),
       page: "instance_setup",
       without_sidebar: true,
       without_secondary_widgets: true,
       no_header: true,
       hide_mobile_dock: true,
       preview?: params["preview"] == "true"
     )
     |> assign_audience(audience(params["for"]))
     |> Phoenix.LiveView.attach_hook(
       :show_visitors,
       :handle_event,
       &Bonfire.UI.Me.InstanceSetup.LiveHandler.show_visitors/3
     )}
  end

  @doc "Loads the widgets of the page `:visitors` or `:members` see."
  def assign_audience(socket, audience) do
    socket
    |> assign(audience: audience)
    |> Bonfire.UI.Common.Widgets.LiveHandler.assign_settings_page(place(audience), :instance,
      for_guests: audience == :visitors
    )
  end

  @doc """
  Whose page an address or event names, visitors' unless it's members'.

      iex> Bonfire.UI.Me.InstanceSetupPagesLive.audience("members")
      :members

      iex> Bonfire.UI.Me.InstanceSetupPagesLive.audience(nil)
      :visitors
  """
  def audience("members"), do: :members
  def audience(_), do: :visitors

  @doc """
  The page's address, with what it shows.

      iex> Bonfire.UI.Me.InstanceSetupPagesLive.current_path(%{audience: :visitors, preview?: false})
      "/settings/instance/setup/pages"

      iex> Bonfire.UI.Me.InstanceSetupPagesLive.current_path(%{audience: :members, preview?: true})
      "/settings/instance/setup/pages?for=members&preview=true"
  """
  def current_path(%{audience: audience, preview?: preview?}) do
    query = if(audience == :members, do: [for: :members], else: [])
    query = if(preview?, do: query ++ [preview: true], else: query)

    if query == [], do: @path, else: @path <> "?" <> URI.encode_query(query)
  end

  defp place(:visitors), do: Bonfire.Web.Views.HomeLive
  defp place(:members), do: Bonfire.Web.Views.DashboardLive

  defp audiences, do: [visitors: l("Visitors"), members: l("Members")]

  defp hint(:visitors), do: l("The homepage, before sign-in")
  defp hint(:members), do: l("The dashboard they start with")

  defp list_label(:visitors), do: l("Homepage")
  defp list_label(:members), do: l("Dashboard")

  defp preview_path(:visitors), do: ~p"/settings/instance/site/preview?empty_widgets=true"
  defp preview_path(:members), do: ~p"/settings/instance/dashboard/preview"

  defp preview_title(:visitors), do: l("Preview of the homepage, as visitors see it")
  defp preview_title(:members), do: l("Preview of the dashboard members start with")
end
