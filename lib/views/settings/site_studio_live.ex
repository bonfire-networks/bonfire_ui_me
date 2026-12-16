defmodule Bonfire.UI.Me.SiteStudioLive do
  @moduledoc """
  The site design Studio (`/settings/instance/site`): a full-screen editor of what visitors see before they join. The guest Home fills the screen as a live preview (`Bonfire.UI.Me.SiteStudioPreviewLive`, framing `Bonfire.UI.Me.SiteStudioHomePreviewLive`), with an inspector beside it: Header (layout, links, announcement), Look (appearance, accent, typeface, corners, name, headline and welcome text, banner and icon) and Homepage (its widgets, edited where the preview was).

  Choices save as they are picked, text with its Save button (`Bonfire.Common.Settings:set`, instance scope); the preview reloads after each save. Visitors may still be served a saved copy of a guest page: Publish clears those copies (`Bonfire.UI.Me.InstanceSettingsLive.publish_guest_pages/1`).

  For people who can configure the instance (`Bonfire.UI.Me.Plugs.InstanceConfigureRequired`).
  """
  use Bonfire.UI.Common.Web, :surface_live_view

  Bonfire.Common.Settings.declare_settings_category(:look_site_design,
    name: l("Site design"),
    parent: :look,
    link: "/settings/instance/site",
    scopes: [:instance],
    order: 2
  )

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
       unpublished: nil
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

  # runs the save itself (`handle_event/3`, through its LiveHandler), so the preview reloads, the status changes and the controls move only once it's saved: a failed save comes back with an error flash (cleared first, so a repeat of the last one counts too), a refused widget drop with a reply
  defp reload_preview(event, params, socket) do
    if reloads_preview?(event) do
      case handle_event(event, params, Phoenix.LiveView.clear_flash(socket, :error)) do
        {:noreply, after_save} ->
          if Phoenix.Flash.get(after_save.assigns.flash, :error),
            do: {:halt, after_save},
            else: {:halt, saved(after_save)}

        {:reply, reply, after_save} ->
          {:halt, reply, after_save}
      end
    else
      {:cont, socket}
    end
  end

  # what a save changes on the page: the preview reloads and the status (the controls follow the saved settings themselves, see `instance_setting/3`)
  defp saved(socket) do
    socket
    |> Phoenix.LiveView.push_event("site_studio:reload", %{})
    |> assign(unpublished: true)
  end

  @doc "Shows the preview at a device width (`data-device` on `#site_studio`, browser state as Customize's tabs) and marks its button."
  def show_device(device) when device in ~w(desktop mobile), do: select("device", device)

  @doc "Shows one of the inspector's tabs (`data-studio-tab` on `#site_studio`) and marks its button."
  def show_tab(tab) when tab in ~w(header look homepage), do: select("studio-tab", tab)

  # sets `data-<name>` on `#site_studio`, and checks the one `[data-<name>-button]` for it
  defp select(name, value) do
    JS.set_attribute({"data-#{name}", value}, to: "#site_studio")
    |> JS.set_attribute({"aria-checked", "false"}, to: "[data-#{name}-button]")
    |> JS.set_attribute({"aria-checked", "true"}, to: "[data-#{name}-button=#{value}]")
  end

  @doc """
  An instance setting as the page holds it, for the Studio's own controls: from the instance settings a save puts in the page's context (`Bonfire.UI.Common.maybe_assign_context/2`), or the app config before any save, as `Bonfire.UI.Common.SettingsRadiosLive` reads its value. A control reading it re-renders after a save, as it reads `@__context__`.
  """
  def instance_setting(context, keys, default \\ nil),
    do:
      Settings.__get__(
        keys,
        default,
        Bonfire.Common.Settings.LiveHandler.scoped(:instance, context)
      )

  @doc "The header layout the Header tab shows as chosen (as `Bonfire.UI.Common.GuestBoardLive.header_layout/0` reads it for visitors). As text: the key is declared as a text enum (there), so a save stores the text, but a value set in config, or saved before the declaration, can be an atom."
  def header_layout(context) do
    case to_string(instance_setting(context, [:ui, :theme, :guest_header])) do
      layout when layout in ["logo_left", "masthead"] -> layout
      _ -> "minimal"
    end
  end

  @doc "The corners the Look tab shows as chosen: `sharp`, `soft` (the theme's own, when none is set) or `round`, as text (see `header_layout/1`)."
  def corners(context),
    do: to_string(instance_setting(context, [:ui, :theme, :guest_corners]) || "soft")

  @doc "Whether the announcement is switched on: on unless switched off (as `Bonfire.UI.Common.GuestBoardLive.announcement_on?/0`)."
  def announcement_on?(context),
    do:
      Types.maybe_to_boolean(
        instance_setting(context, [:ui, :theme, :guest_announcement_on], true)
      ) != false

  @doc "Saves an uploaded banner or icon as the instance's Identity page does (`Bonfire.Common.Settings.LiveHandler.set_image_setting/5`), then asks the preview to reload and marks the page unpublished: the upload components save on their own, so the page's reload hook doesn't see it."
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
    with {:noreply, socket} <-
           Bonfire.Common.Settings.LiveHandler.handle_event("set", params, socket) do
      {:noreply, saved(socket)}
    end
  end

  def handle_event("announcement_change", _params, socket), do: {:noreply, socket}
end
