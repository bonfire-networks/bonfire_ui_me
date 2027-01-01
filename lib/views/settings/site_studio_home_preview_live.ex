defmodule Bonfire.UI.Me.SiteStudioHomePreviewLive do
  @moduledoc """
  The guest Home as a visitor sees it, for the site design Studio's preview (`/settings/instance/site/preview`, framed by `Bonfire.UI.Me.SiteStudioLive`).

  Only people who can configure the instance may open it (`Bonfire.UI.Me.Plugs.InstanceConfigureRequired` on the route, with `as_guest`). It then renders as a guest: no current user, so the widgets, the people line, the look and the language are the ones visitors get; no redirect to the dashboard (`HomeLive`'s `:pre_mount`); and never from the saved copies visitors are served, as its route isn't a cacheable one. The page loads without a live connection, as a guest's does; the live plug here is for one opened by hand.

  With `?empty_widgets=true` each widget that is still empty keeps its place, with a note on when it will show (`Bonfire.UI.Common.WidgetEmptyNoteLive`), as a new instance's homepage would otherwise look nearly blank (`Bonfire.UI.Me.InstanceSetupPagesLive`).

  Same assigns and template as the flavour's `Bonfire.Web.Views.HomeLive`, called at runtime, as that module lives in the app rather than in this extension.
  """
  use Bonfire.UI.Common.Web, :surface_live_view

  @home_live Bonfire.Web.Views.HomeLive

  on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.InstanceConfigureRequired]}
  on_mount {__MODULE__, :as_guest}

  # whoever opened it has been checked: from here on, render as a visitor
  def on_mount(:as_guest, params, _session, socket) do
    {:cont,
     assign_global(socket,
       current_user: nil,
       current_user_id: nil,
       current_account: nil,
       current_account_id: nil,
       preview_empty_widgets: params["empty_widgets"] == "true"
     )}
  end

  def mount(params, session, socket), do: apply(@home_live, :mount, [params, session, socket])

  def render(assigns), do: apply(@home_live, :render, [assigns])
end
