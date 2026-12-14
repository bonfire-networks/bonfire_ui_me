defmodule Bonfire.UI.Me.ResetSubscriptionLinkLive do
  @moduledoc """
  A "Reset link" button for one feed, for a signed-in user (nothing for a guest, who has no token): it ends the links the user subscribed to that feed with, and those of every profile, group and topic (`Bonfire.Me.Auth.URIAuthToken.rotate/2`, through `Bonfire.Me.Auth.URIAuthToken.LiveHandler`). After it, the caller's links are signed again on their next render.

  Limitation: it ends every older link of the feed, so each feed reader or calendar app needs the new link. Cost: one settings write.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "The name of the feed, as in its URL."
  prop feed_name, :any, required: true

  @doc "The component to send the event to (its `@myself`), so its links are signed again; the page's LiveView by default."
  prop target, :any, default: nil

  @doc "The classes of the button."
  prop class, :css_class, default: "btn btn-ghost btn-sm text-muted"

  def render(assigns) do
    ~F"""
    <button
      :if={current_user_id(@__context__)}
      type="button"
      data-role="reset_link"
      phx-click="Bonfire.Me.Auth.URIAuthToken:reset"
      phx-value-id={@feed_name}
      phx-target={@target}
      data-confirm={l("End the links of this feed? This also ends its links for every profile, group and topic.")}
      title={l("Ends the links you subscribed to this feed with, and for every profile, group and topic.")}
      class={@class}
    >{l("Reset link")}</button>
    """
  end
end
