defmodule Bonfire.UI.Me.InstanceDashboardPreviewLive do
  @moduledoc """
  The dashboard a new member starts with, for the preview on `Bonfire.UI.Me.InstanceSetupPagesLive` (`/settings/instance/dashboard/preview`): the instance's widgets rather than the viewer's own arrangement of theirs, nothing to edit, and a note in place of each widget that is still empty.

  It is rendered for the person who opened it, who can configure the instance, so what depends on who is looking (eg. their feed) is theirs.

  Same assigns and template as the flavour's `Bonfire.Web.Views.DashboardLive`, called at runtime, as `Bonfire.UI.Me.SiteStudioHomePreviewLive` does with the homepage.
  """
  use Bonfire.UI.Common.Web, :surface_live_view

  @dashboard_live Bonfire.Web.Views.DashboardLive

  on_mount {LivePlugs,
            [
              Bonfire.UI.Me.LivePlugs.LoadCurrentUser,
              Bonfire.UI.Me.LivePlugs.InstanceConfigureRequired
            ]}

  def mount(params, session, socket) do
    with {:ok, socket} <- apply(@dashboard_live, :mount, [params, session, socket]) do
      {:ok,
       socket
       |> assign_global(preview_empty_widgets: true)
       |> assign(instance_widgets(current_user(socket)))}
    end
  end

  def render(assigns), do: apply(@dashboard_live, :render, [assigns])

  # as the dashboard's own, minus what makes it editable
  defp instance_widgets(user) do
    assigns = Bonfire.UI.Common.Widgets.place_assigns(@dashboard_live, user, nil, scope: :instance)

    assigns
    |> Keyword.merge(editable_widgets: nil, widgets_addable: %{})
    |> Keyword.update!(:sidebar_widgets, &Keyword.merge(&1, editable: nil, addable: []))
  end
end
