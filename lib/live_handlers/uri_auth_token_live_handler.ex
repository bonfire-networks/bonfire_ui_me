defmodule Bonfire.Me.Auth.URIAuthToken.LiveHandler do
  @moduledoc "Events that end the links the user subscribed with (`Bonfire.Me.Auth.URIAuthToken`): one feed's (`reset`, from `Bonfire.UI.Me.ResetSubscriptionLinkLive`) or all of them (`reset_all`, from `Bonfire.UI.Me.ResetSubscriptionLinksLive`)."
  use Bonfire.UI.Common.Web, :live_handler

  alias Bonfire.Me.Auth.URIAuthToken

  # a feed's name is that of its URL (`/feed/<name>/...`), which is its preset's id
  def handle_event("reset", %{"id" => feed}, socket) do
    user = current_user_required!(socket)

    case URIAuthToken.rotate(user, feed) do
      {:ok, _} ->
        # a new value, so a component that signs links from it (eg. `Bonfire.UI.Social.SubscribeFeedLinksLive`) signs them again
        {:noreply,
         socket
         |> assign(:subscription_links_reset, System.unique_integer([:positive, :monotonic]))
         |> assign_flash(
           :info,
           l("The links of this feed no longer work, so subscribe again to get new ones.")
         )}

      {:error, error} ->
        {:noreply, assign_error(socket, error)}
    end
  end

  def handle_event("reset_all", _params, socket) do
    user = current_user_required!(socket)

    case URIAuthToken.rotate_all(user) do
      {:ok, _} ->
        {:noreply,
         assign_flash(
           socket,
           :info,
           l(
             "Every subscription link you had no longer works, so subscribe again to get new ones."
           )
         )}

      {:error, error} ->
        {:noreply, assign_error(socket, error)}
    end
  end
end
