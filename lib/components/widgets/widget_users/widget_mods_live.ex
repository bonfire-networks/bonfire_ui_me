defmodule Bonfire.UI.Me.WidgetModsLive do
  @moduledoc """
  The instance's moderators, with a button to message them all. Renders nothing when there are none to show.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  declare_widget(l("Moderators"),
    id: :mods,
    skeleton: :people,
    description: l("Who to turn to")
  )

  prop widget_title, :string, default: nil

  @doc "The moderators the viewer (a context, a user or nil) may see (`Bonfire.Me.Users.list_visible_moderators/2`), none when the load fails."
  def load(viewer, opts \\ []) do
    Bonfire.Me.Users.list_visible_moderators(
      viewer,
      opts
      # a failed load shows no moderators, instead of taking the page down
      |> Keyword.put(:guard, true)
      |> Keyword.put(:fallback, [])
    )
  end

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
