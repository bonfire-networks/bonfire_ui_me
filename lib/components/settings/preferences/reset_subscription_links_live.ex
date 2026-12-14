defmodule Bonfire.UI.Me.ResetSubscriptionLinksLive do
  @moduledoc """
  A button on the settings page that ends every link the user subscribed with (the Atom, RSS and calendar links that carry their token): `Bonfire.Me.Auth.URIAuthToken.rotate_all/1`, through `Bonfire.Me.Auth.URIAuthToken.LiveHandler`. One feed's links are ended from its row in the feed settings instead.

  Limitation: it cannot end one link, only all of them; each feed reader or calendar app then needs a new link. Cost: one settings write.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  # the name and description are shown by the settings page, so this has no text of its own besides the button
  declare_settings_component(l("Subscription links"),
    icon: "ph:key-duotone",
    description:
      l(
        "Feed readers and calendar apps read your private posts and events through a secret in their link. Anyone with the link can read what you can, until you reset it."
      ),
    scope: :user
  )

  prop scope, :any, default: :user

  def render(assigns) do
    ~F"""
    <button
      type="button"
      data-role="reset_all_subscription_links"
      phx-click="Bonfire.Me.Auth.URIAuthToken:reset_all"
      data-confirm={l("End every subscription link? Each feed reader and calendar app needs a new link.")}
      class="btn btn-sm btn-outline mt-4"
    >{l("Reset all subscription links")}</button>
    """
  end
end
