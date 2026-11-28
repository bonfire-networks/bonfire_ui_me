defmodule Bonfire.UI.Me.WidgetModsLive do
  @moduledoc """
  The instance's moderators, with a button to message them all. Renders nothing when there are none to show.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  declare_widget(l("Moderators"), id: :mods, skeleton: :people)

  prop widget_title, :string, default: nil

  def handle_event("reset", _, socket) do
    Bonfire.Me.Users.list_declared_moderators(cache: :reset)

    {:noreply,
     socket
     #  TODO: how to update them without reloading or making this a stateful component
     |> assign_flash(
       :info,
       l("Moderators have been refreshed.") <>
         " " <> l("You need to reload to see updates, if any.")
     )}
  end
end
