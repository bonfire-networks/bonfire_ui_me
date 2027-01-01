defmodule Bonfire.UI.Me.LivePlugs.OfferInstanceSetup do
  @moduledoc """
  Takes the founder of a new instance to its setup page (`Bonfire.UI.Me.InstanceSetupLive`), until it is saved or skipped.

  On the dashboard rather than after creating a profile, because every way in ends there: the web form, an organisation's team page, a sign-up made in an app, or signing in after going back to an app.
  """

  use Bonfire.UI.Common.Web, :live_plug

  alias Bonfire.UI.Me.InstanceSetup.LiveHandler, as: InstanceSetup

  @behaviour Bonfire.UI.Common.LivePlugModule

  def on_mount(:default, params, session, socket) do
    with {:ok, socket} <- mount(params, session, socket) do
      {:cont, socket}
    end
  end

  def mount(_params, _session, socket) do
    if InstanceSetup.offer?(socket),
      do: {:halt, redirect_to(socket, "/settings/instance/setup")},
      else: {:ok, socket}
  end
end
