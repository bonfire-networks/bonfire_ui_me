defmodule Bonfire.UI.Me.MessageModeratorsLive do
  @moduledoc """
  A button to message all the people who can moderate the instance at once, and not pick one of them.

  It opens the message composer addressed to the instance's federation bot, labelled "The moderators of this instance": a message to the bot reaches them all (`Bonfire.Messages.send/3`). Someone not logged in gets a remote interaction link, as for the reply button and the "Send a message" item of a profile, to message the bot from their own instance, unless the instance doesn't federate.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop class, :css_class, default: "btn btn-sm btn-outline border-divider normal-case gap-2"

  @doc ~s(The visible text, eg. a short "Message" beside the moderators' heading; its accessible name stays "Message the moderators".)
  prop label, :string, default: nil

  data name, :string, default: nil
  data text, :string, default: nil

  def render(assigns) do
    bot = bot()
    name = l("Message the moderators")

    assigns
    |> assign(name: name, text: assigns[:label] || name)
    |> assign(:bot_id, id(bot))
    |> assign(:bot_url, if(bot, do: URIs.canonical_url(bot)))
    |> assign(:remote_interaction?, remote_interaction?())
    |> render_sface()
  end

  # someone not logged in can only message from their own instance, which can't reach this one with federation off (manual mode, `nil`, still lets it in)
  defp remote_interaction? do
    maybe_apply(Bonfire.Federate.ActivityPub, :federating?, [], fallback_return: false) != false
  end

  # made if it is not there yet: the composer needs a recipient that exists
  defp bot do
    maybe_apply(
      Bonfire.Federate.ActivityPub.AdapterUtils,
      :get_or_create_service_character,
      [],
      fallback_return: nil
    )
  end
end
