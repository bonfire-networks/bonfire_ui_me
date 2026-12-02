defmodule Bonfire.UI.Me.SiteStudioLive do
  @moduledoc """
  The site design Studio (`/settings/instance/site`): a full-screen editor of what visitors see before they join. The guest Home fills the screen as a live preview (`Bonfire.UI.Me.SiteStudioPreviewLive`, framing `Bonfire.UI.Me.SiteStudioHomePreviewLive`), with an inspector beside it: Header (layout, links, announcement), Look (appearance, accent, typeface, corners, name, headline and welcome text, banner and icon) and Homepage (its widgets, edited where the preview was).

  Choices save as they are picked, text with its Save button (`Bonfire.Common.Settings:set`, instance scope); the preview reloads after each save. Visitors may still be served a saved copy of a guest page: Publish clears those copies (`Bonfire.UI.Me.InstanceSettingsLive.refresh_guest_pages/1`).

  For people who can configure the instance (`Bonfire.UI.Me.Plugs.InstanceConfigureRequired`).
  """
  use Bonfire.UI.Common.Web, :surface_live_view
  alias Phoenix.LiveView.JS

  on_mount {LivePlugs,
            [
              Bonfire.UI.Me.LivePlugs.LoadCurrentUser,
              Bonfire.UI.Me.LivePlugs.InstanceConfigureRequired
            ]}

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       page_title: l("Site design"),
       page: "site_studio",
       selected_tab: "site",
       scope: :instance,
       # the Studio is its own full screen: no app sidebars, header or dock
       without_sidebar: true,
       without_secondary_widgets: true,
       no_header: true,
       hide_mobile_dock: true,
       # nil until something changes on this page, then true until Publish
       unpublished: nil,
       # as assigns so a save re-renders the controls: a setting read in the template isn't tracked
       guest_header: Bonfire.UI.Common.GuestBoardLive.header_layout(),
       guest_corners: Bonfire.UI.Common.GuestBoardLive.corners() || "soft",
       announcement_on: Bonfire.UI.Common.GuestBoardLive.announcement_on?(),
       announcement: Config.get([:ui, :theme, :guest_announcement], nil),
       # only a name the instance set: the fallback is the field's placeholder, so Save doesn't store it
       instance_name: Config.get([:ui, :theme, :instance_name], nil),
       instance_tagline: Config.get([:ui, :theme, :instance_tagline], nil),
       welcome_text: Config.get([:ui, :theme, :instance_welcome, :description], nil)
     )
     |> Bonfire.UI.Common.Widgets.LiveHandler.assign_settings_page(
       Bonfire.Web.Views.HomeLive,
       :instance,
       for_guests: true
     )
     |> Phoenix.LiveView.attach_hook(:reload_preview, :handle_event, &reload_preview/3)}
  end

  @doc """
  Whether an event saves a setting or a homepage widget, after which the preview reloads.

      iex> Bonfire.UI.Me.SiteStudioLive.reloads_preview?("Bonfire.Common.Settings:set")
      true

      iex> Bonfire.UI.Me.SiteStudioLive.reloads_preview?("publish")
      false
  """
  def reloads_preview?(event),
    do: String.starts_with?(event, ["Bonfire.Common.Settings:", "Bonfire.UI.Common.Widgets:"])

  # runs the save itself (`handle_event/3`, through its LiveHandler), so the preview reloads, the status changes and the controls move only once it's saved: a failed save comes back with an error flash, a refused widget drop with a reply
  defp reload_preview(event, params, socket) do
    if reloads_preview?(event) do
      case handle_event(event, params, socket) do
        {:noreply, after_save} ->
          if save_failed?(socket, after_save),
            do: {:halt, after_save},
            else: {:halt, saved(after_save, params)}

        {:reply, reply, after_save} ->
          {:halt, reply, after_save}
      end
    else
      {:cont, socket}
    end
  end

  defp save_failed?(before, after_save) do
    error = Phoenix.Flash.get(after_save.assigns.flash, :error)
    not is_nil(error) and error != Phoenix.Flash.get(before.assigns.flash, :error)
  end

  # what a save changes on the page: the preview reloads, the status, and the Studio's own controls
  defp saved(socket, params) do
    socket
    |> Phoenix.LiveView.push_event("site_studio:reload", %{})
    |> assign(unpublished: true)
    |> assign(studio_choices(params))
  end

  @doc "Shows the preview at a device width (`data-device` on `#site_studio`, browser state as Customize's tabs) and marks its button."
  def show_device(js \\ %JS{}, device) when device in ~w(desktop mobile) do
    js
    |> JS.set_attribute({"data-device", device}, to: "#site_studio")
    |> JS.set_attribute({"aria-checked", "false"}, to: "[data-device-button]")
    |> JS.set_attribute({"aria-checked", "true"}, to: "[data-device-button=#{device}]")
  end

  @doc "Shows one of the inspector's tabs (`data-studio-tab` on `#site_studio`) and marks its button."
  def show_tab(js \\ %JS{}, tab) when tab in ~w(header look homepage) do
    js
    |> JS.set_attribute({"data-studio-tab", tab}, to: "#site_studio")
    |> JS.set_attribute({"aria-checked", "false"}, to: "[data-studio-tab-button]")
    |> JS.set_attribute({"aria-checked", "true"}, to: "[data-studio-tab-button=#{tab}]")
  end

  @doc """
  The Studio's own choices a save sends, as assigns, so its controls show them once saved.

      iex> Bonfire.UI.Me.SiteStudioLive.studio_choices(%{"ui" => %{"theme" => %{"guest_header" => "masthead"}}})
      [guest_header: "masthead"]

      iex> Bonfire.UI.Me.SiteStudioLive.studio_choices(%{"ui" => %{"theme" => %{"guest_announcement_on" => "false"}}})
      [announcement_on: false]

      iex> Bonfire.UI.Me.SiteStudioLive.studio_choices(%{"ui" => %{"theme" => %{"instance_name" => "Riverside"}}})
      [instance_name: "Riverside"]

      iex> Bonfire.UI.Me.SiteStudioLive.studio_choices(%{"ui" => %{"theme" => %{"instance_welcome" => %{"description" => "Hello"}}}})
      [welcome_text: "Hello"]
  """
  def studio_choices(%{"ui" => %{"theme" => theme}}) when is_map(theme) do
    Enum.flat_map(theme, fn
      {"guest_header", value} -> [guest_header: value]
      {"guest_corners", value} -> [guest_corners: value]
      {"guest_announcement_on", value} -> [announcement_on: Types.maybe_to_boolean(value) == true]
      {"guest_announcement", value} -> [announcement: value]
      {"instance_name", value} -> [instance_name: value]
      {"instance_tagline", value} -> [instance_tagline: value]
      {"instance_welcome", %{"description" => value}} -> [welcome_text: value]
      _ -> []
    end)
  end

  def studio_choices(_), do: []

  @doc "Saves an uploaded banner or icon as the instance's config tab does (`Bonfire.Me.Profiles.LiveHandler.set_image_setting/5`), then asks the preview to reload and marks the page unpublished: the upload components save on their own, so the page's reload hook doesn't see it."
  def set_image_setting(type, scope, uploaded_media, settings_key, socket) do
    case Bonfire.Me.Profiles.LiveHandler.set_image_setting(
           type,
           scope,
           uploaded_media,
           settings_key,
           socket
         ) do
      {:noreply, socket} ->
        send(self(), {:assign, unpublished: true})
        {:noreply, Phoenix.LiveView.push_event(socket, "site_studio:reload", %{})}

      other ->
        other
    end
  end

  def handle_event("publish", _params, socket) do
    case Bonfire.UI.Me.InstanceSettingsLive.publish_guest_pages(socket) do
      {:ok, socket} -> {:noreply, assign(socket, unpublished: false)}
      {:error, socket} -> {:noreply, socket}
    end
  end

  # the announcement form: flipping its switch saves the whole form (the line typed so far with it); typing alone waits for Save
  def handle_event(
        "announcement_change",
        %{"_target" => ["ui", "theme", "guest_announcement_on"]} = params,
        socket
      ) do
    with {:noreply, socket} <- Bonfire.Common.Settings.LiveHandler.handle_event("set", params, socket) do
      {:noreply, saved(socket, params)}
    end
  end

  def handle_event("announcement_change", _params, socket), do: {:noreply, socket}
end
