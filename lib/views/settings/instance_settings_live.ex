defmodule Bonfire.UI.Me.InstanceSettingsLive do
  use Bonfire.UI.Common.Web, :surface_live_view
  # import Untangle

  on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]}

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       page_title: l("Instance Settings"),
       #  without_secondary_widgets: true,
       nav_items: Bonfire.UI.Me.InstanceSidebarSettingsNavLive.declared_nav() |> List.wrap(),
       without_sidebar: :minimal,
       back: true,
       selected_tab: "intro",
       id: nil,
       section: nil,
       page: "instance_settings",
       scope: :instance,
       # for the homepage's "Refresh for visitors" button
       can_configure_instance: Bonfire.Common.Settings.can_configure_instance?(socket),
       read_only: false
     )
     # who may open the tab, checked before any `handle_params` clause below assigns it
     |> Phoenix.LiveView.attach_hook(:instance_settings_access, :handle_params, &check_access/3)
     # the Dashboard and About tabs show their own sidebar list, so the layout's sidebar is hidden there and back on for any other tab, the Homepage tab included
     |> Phoenix.LiveView.attach_hook(:dashboard_tab_layout, :handle_params, fn params,
                                                                               _url,
                                                                               socket ->
       {:cont,
        assign(socket,
          without_secondary_widgets: params["tab"] == "dashboard" and params["place"] != "home"
        )}
     end)}
  end

  # Each tab declares who may change it or only look at it (`Bonfire.UI.Me.InstanceSettings`). Refused before the tab is assigned, and sent to the error page rather than raised: raised here, the error would only become a notice (`Bonfire.UI.Common.ErrorHandling.undead/3`) and the page would still render its default tab.
  defp check_access(params, _url, socket) do
    case page_access(params, socket) do
      nil ->
        {:halt,
         socket
         |> assign_error(:unauthorized)
         |> redirect_to("/error/unauthorized")}

      access ->
        {:cont, assign(socket, read_only: access == :read)}
    end
  end

  # search results are filtered per viewer by `search/3`, so the page opens as the bare page does
  defp page_access(%{"tab" => "search"}, socket), do: page_access(%{}, socket)

  defp page_access(%{"tab" => _} = params, socket),
    do: Bonfire.UI.Me.InstanceSettings.access(socket, access_tab(params))

  # the bare page: the user menu link's own check; `:edit` as it holds no setting to disable
  defp page_access(_params, socket),
    do: if(Bonfire.UI.Me.InstanceSettings.any_access?(socket), do: :edit)

  # the tab as the clauses below see it, after the `boundaries/` unwrap
  defp access_tab(%{"tab" => "boundaries", "id" => sub_tab}), do: sub_tab
  defp access_tab(%{"tab" => tab}), do: tab

  # Unwrap /settings/instance/boundaries/:sub_tab which otherwise matches
  # /settings/instance/:tab/:id as {tab: "boundaries", id: sub_tab}.
  def handle_params(%{"tab" => "boundaries", "id" => sub_tab} = params, url, socket) do
    handle_params(
      params
      |> Map.put("tab", sub_tab)
      |> Map.put("id", params["section"])
      |> Map.delete("section"),
      url,
      socket
    )
  end

  # No scope switcher on the instance-wide blocks pages: there's no per-user or
  # per-account equivalent (account-level blocks don't exist, and /settings/user/blocked
  # has no settings page → "No settings available"), so showing the persona toggle was
  # broken. See bonfire-app#2018. `page_header_aside: nil` also clears any stale aside
  # carried over from a previous navigation.
  def handle_params(%{"tab" => tab} = params, _url, socket)
      when tab in ["blocked", "ghosted", "silenced"] do
    {:noreply,
     assign(
       socket,
       back: true,
       page_title: String.capitalize(tab),
       selected_tab: tab,
       id: params["id"],
       section: params["section"],
       page_header_aside: nil
     )}
  end

  def handle_params(%{"tab" => "preferences" = tab} = params, _url, socket) do
    id = params["id"]

    {:noreply,
     assign(
       socket,
       back: true,
       page_title: l("Default User Preferences"),
       selected_tab: tab,
       id: id,
       page_header_aside: [
         {Bonfire.UI.Me.SettingsLive.PreferencesHeaderAsideLive,
          [
            scope: :instance,
            id: id
          ]}
       ]
     )}
  end

  def handle_params(%{"tab" => "bonfire_" <> extension_shortname = tab}, url, socket) do
    extension = Bonfire.Common.ExtensionModule.extension(tab)

    {:noreply,
     assign(
       socket,
       back: true,
       page_title:
         Bonfire.UI.Me.SettingsViewLive.link_title(url) || e(extension, :name, nil) ||
           String.capitalize(extension_shortname),
       selected_tab: tab,
       page_header_aside: [
         {Bonfire.UI.Me.SettingsLive.PreferencesHeaderAsideLive,
          [
            selected_tab: tab,
            scope: :instance
          ]}
       ]
     )}
  end

  def handle_params(%{"tab" => "members"}, _url, socket) do
    {:noreply,
     assign(
       socket,
       back: true,
       page_title: l("Members"),
       selected_tab: "members",
       page_header_aside: nil
     )}
  end

  def handle_params(%{"tab" => "remote_users"}, _url, socket) do
    {:noreply,
     assign(
       socket,
       back: true,
       page_title: l("Known remote users"),
       selected_tab: "remote_users",
       page_header_aside: nil
     )}
  end

  def handle_params(%{"tab" => "remote_instances"}, _url, socket) do
    {:noreply,
     assign(
       socket,
       back: true,
       page_title: l("Known remote instances"),
       selected_tab: "remote_instances",
       page_header_aside: nil
     )}
  end

  def handle_params(%{"tab" => "prune_remote"}, _url, socket) do
    {:noreply,
     assign(
       socket,
       back: true,
       page_title: l("Prune remote content"),
       selected_tab: "prune_remote",
       page_header_aside: nil
     )}
  end

  # the instance's widgets, one place per tab: members' dashboard (default), the homepage for visitors (`?place=home`) or the About page (`?place=about`)
  def handle_params(%{"tab" => "dashboard"} = params, _url, socket) do
    place = if(params["place"] in ["home", "about"], do: params["place"], else: "dashboard")

    socket =
      assign(
        socket,
        back: true,
        page_title: l("Widgets"),
        selected_tab: "dashboard",
        place: place,
        page_header_aside: nil
      )

    {place_module, opts} =
      case place do
        # the homepage offers what guests can see
        "home" -> {Bonfire.Web.Views.HomeLive, [for_guests: true]}
        # members see it too, so it also offers what only they can see, which guests don't get
        "about" -> {Bonfire.Web.Views.AboutLive, []}
        _ -> {Bonfire.Web.Views.DashboardLive, []}
      end

    {:noreply,
     Bonfire.UI.Common.Widgets.LiveHandler.assign_settings_page(
       socket,
       place_module,
       :instance,
       opts
     )}
  end

  def handle_params(%{"tab" => "federation_status"}, _url, socket) do
    {:noreply,
     assign(
       socket,
       back: true,
       page_title: l("Federation status"),
       selected_tab: "federation_status",
       page_header_aside: nil
     )}
  end

  # the results page of a settings search, its term in `?q=` (`Bonfire.UI.Me.SettingsSearchLive`)
  def handle_params(%{"tab" => "search" = tab} = params, _url, socket) do
    {:noreply,
     socket
     |> assign(
       back: true,
       page_title: l("Search settings"),
       selected_tab: tab,
       search_term: params["q"],
       page_header_aside: nil
     )
     # the one search, for the results and the sidebar's filtered nav
     |> Bonfire.UI.Me.SettingsSearchLive.assign_results(params["q"], :instance)}
  end

  def handle_params(%{"tab" => tab} = params, url, socket) do
    extension = Bonfire.Common.ExtensionModule.extension(tab)

    {:noreply,
     assign(
       socket,
       back: true,
       page_title:
         Bonfire.UI.Me.SettingsViewLive.link_title(url) || e(extension, :name, nil) ||
           Bonfire.UI.Me.SettingsViewLive.get_title(tab) || String.capitalize(tab),
       selected_tab: tab,
       id: params["id"],
       section: params["section"],
       page_header_aside: [
         {Bonfire.UI.Me.SettingsLive.PreferencesHeaderAsideLive,
          [
            selected_tab: tab,
            scope: :instance
          ]}
       ]
     )}
  end

  def handle_params(_, _url, socket) do
    {:noreply, assign(socket, page_header_aside: nil)}
  end

  # the `:cacheable_page` routes (`lib/bonfire/web/router/routes.ex`), which carry the instance's look; `/about/:section` pages are cleared under `/about` below
  @guest_pages ["/", "/about", "/conduct", "/privacy", "/impressum", "/changelog"]

  @doc "Clears the saved copies of the guest pages that visitors are served, so they see the instance's changes now (its homepage, look, name and images), without telling the admin (`publish_guest_pages/1` does). For people who can configure the instance: `:ok`, or `{:error, :unauthorized}`."
  # That's the pages saved on disk (`Bonfire.UI.Common.StaticGenerator`, which guests are always served from when a page is saved there), cleared right away, `/about/<section>` pages included; and, for the pages listed (not each `/about/<section>`), any proxy or CDN set up (`Bonfire.Common.Cache.HTTPPurge`).
  def refresh_guest_pages(socket) do
    if Bonfire.Common.Settings.can_configure_instance?(socket) do
      Bonfire.UI.Common.Cache.HTTPPurge.StaticGenerator.bust_urls(@guest_pages)
      # and every saved page under it, eg. `/about/rules`
      Bonfire.UI.Common.Cache.HTTPPurge.StaticGenerator.bust_tags(["/about"])
      purge_proxies()
      :ok
    else
      {:error, :unauthorized}
    end
  end

  # any proxy or CDN set up, in the background
  defp purge_proxies do
    for adapter <- Bonfire.Common.Cache.HTTPPurge.adapters(),
        adapter != Bonfire.UI.Common.Cache.HTTPPurge.StaticGenerator do
      Task.start(fn -> adapter.bust_urls(@guest_pages) end)
    end
  end

  @doc """
  Clears the saved copies of the guest pages that visitors are served, so they see the instance's changes now, and tells the admin how it went: `{:ok, socket}` or `{:error, socket}`, with a flash either way ("Refresh for visitors" here, Publish in the site design Studio). For people who can configure the instance.
  """
  def publish_guest_pages(socket) do
    case refresh_guest_pages(socket) do
      :ok ->
        {:ok, assign_flash(socket, :info, l("Visitors will see your changes now."))}

      _ ->
        {:error, assign_flash(socket, :error, l("You can't publish changes to this instance."))}
    end
  end

  def handle_event("refresh_homepage", _params, socket) do
    {_, socket} = publish_guest_pages(socket)
    {:noreply, socket}
  end

  def handle_event("validate", _params, socket) do
    {:noreply, socket}
  end

  # Catch-all for events from child components
  def handle_event(_event, _params, socket) do
    {:noreply, socket}
  end
end
