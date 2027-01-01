defmodule Bonfire.UI.Me.InstanceSetupLookLive do
  @moduledoc """
  The top of the first page of setting up a new instance (`Bonfire.UI.Me.InstanceSetupLive`): its colour, banner and icon, which people see when they sign up.

  Everything in it is optional, and saved as it is picked, with the controls of the site design Studio (`Bonfire.UI.Me.SiteStudioLive`), which has the rest of the look. The welcome text isn't here because the sign-up page an invite link opens doesn't show it.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop banner, :string, default: nil
  prop icon, :string, default: nil

  @doc "The name's field, which goes under the icon though it belongs to the page's own form."
  slot default, required: true

  @doc "Saves an uploaded banner or icon (`Bonfire.Common.Settings.LiveHandler.set_image_setting/5`), then tells the page: the upload components save on their own, and would be given the page's old image back when it next renders, eg. as a colour is picked."
  def set_image(kind, scope, uploaded_media, settings_key, socket) do
    with {:noreply, socket} <-
           Bonfire.Common.Settings.LiveHandler.set_image_setting(
             kind,
             scope,
             uploaded_media,
             settings_key,
             socket
           ) do
      send(self(), {:assign, [{kind, assigns(socket)[:src]}]})
      # as `Bonfire.UI.Me.InstanceSetup.LiveHandler.show_visitors/3` does for the colour
      Bonfire.UI.Me.InstanceSettingsLive.refresh_guest_pages(socket)
      {:noreply, socket}
    end
  end

  @doc "Tells the page whether a banner or icon is on its way, as leaving before it arrives would lose it."
  def set_uploading(:banner, uploading?), do: send(self(), {:assign, banner_uploading?: uploading?})
  def set_uploading(:icon, uploading?), do: send(self(), {:assign, icon_uploading?: uploading?})
end
