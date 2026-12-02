defmodule Bonfire.UI.Me.SiteStudioHomePreviewLive do
  @moduledoc """
  The guest Home as a visitor sees it, for the site design Studio's preview (`/settings/instance/site/preview`, framed by `Bonfire.UI.Me.SiteStudioLive`).

  Only people who can configure the instance may open it (`Bonfire.UI.Me.Plugs.InstanceConfigureRequired` on the route, and its live plug here for the live connection). It then renders as a guest: no current user, so the widgets, the people line and the look are the ones visitors get; no redirect to the dashboard (`HomeLive`'s `:pre_mount`); and never from the saved copies visitors are served, which signed-in requests skip.

  Same assigns and template as the flavour's `Bonfire.Web.Views.HomeLive`, called at runtime, as that module lives in the app rather than in this extension.
  """
  use Bonfire.UI.Common.Web, :surface_live_view

  @home_live Bonfire.Web.Views.HomeLive

  on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.InstanceConfigureRequired]}
  on_mount {__MODULE__, :as_guest}

  # whoever opened it has been checked: from here on, render as a visitor, with the instance's look as `Bonfire.UI.Me.LivePlugs.LoadCurrentUser` gives a guest
  def on_mount(:as_guest, _params, _session, socket) do
    {:cont,
     socket
     |> assign_global(
       current_user: nil,
       current_user_id: nil,
       current_account: nil,
       current_account_id: nil
     )
     |> Bonfire.UI.Common.ThemeHelper.push_current_theme()}
  end

  def mount(params, session, socket), do: apply(@home_live, :mount, [params, session, socket])

  def render(assigns), do: apply(@home_live, :render, [assigns])
end
