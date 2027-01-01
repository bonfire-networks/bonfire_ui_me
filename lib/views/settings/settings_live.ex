defmodule Bonfire.UI.Me.SettingsLive do
  use Bonfire.UI.Common.Web, :surface_live_view

  on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.UserRequired]}

  def mount(_params, _session, socket) do
    {:ok,
     socket
     # |> assign(:without_sidebar,  true)
     |> assign(
       scope: e(assigns(socket), :live_action, :user),
       page_title: l("Settings"),
       back: true,
       #  without_secondary_widgets: true,
       nav_items: Bonfire.UI.Me.SidebarSettingsNavLive.declared_nav() |> List.wrap(),
       without_sidebar: :minimal,
       selected_tab: nil,
       members: nil,
       id: nil,
       section: nil,
       page: "settings"
     )
     # the Dashboard tab shows its own sidebar list, so the layout's sidebar is hidden there and back on for any other tab
     |> Phoenix.LiveView.attach_hook(:dashboard_tab_layout, :handle_params, fn params,
                                                                               _url,
                                                                               socket ->
       socket = assign(socket, without_secondary_widgets: params["tab"] == "dashboard")

       {:cont,
        if(params["tab"] == "dashboard",
          do:
            Bonfire.UI.Common.Widgets.LiveHandler.assign_settings_page(
              socket,
              Bonfire.Web.Views.DashboardLive,
              assigns(socket)[:scope]
            ),
          else: socket
        )}
     end)}

    # |> IO.inspect
  end

  def handle_params(%{"tab" => "preferences" = tab} = params, _url, socket) do
    scope = assigns(socket)[:scope]
    id = params["id"]

    {:noreply,
     assign(
       socket,
       back: true,
       id: id,
       page_title: l("%{scope} Preferences", scope: String.capitalize(to_string(scope))),
       selected_tab: tab,
       page_header_aside: [
         {Bonfire.UI.Me.SettingsLive.PreferencesHeaderAsideLive,
          [
            scope: scope,
            id: id
          ]}
       ]
     )}
  end

  def handle_params(%{"tab" => tab, "id" => id} = params, _url, socket) do
    {:noreply,
     assign(socket,
       back: true,
       selected_tab: tab,
       id: id,
       section: params["section"],
       page_header_aside: nil
     )}
  end

  def handle_params(%{"tab" => "shared_user" = tab}, _url, socket) do
    {:noreply,
     assign(
       socket,
       back: true,
       page_title: l("Team Profile"),
       selected_tab: tab,
       page_header_aside: nil
     )}
  end

  def handle_params(%{"tab" => "profile" = tab}, _url, socket) do
    {:noreply,
     assign(
       socket,
       back: true,
       page_title: l("Profile"),
       selected_tab: tab,
       page_header_aside: nil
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
            scope: assigns(socket)[:scope]
          ]}
       ]
     )}
  end

  # account settings have no search, so the account URL goes to the user's search with the same term rather than a titled empty page
  def handle_params(%{"tab" => "search"} = params, _url, %{assigns: %{scope: :account}} = socket) do
    {:noreply,
     params["q"]
     |> account_search_path()
     |> then(&redirect_to(socket, &1))}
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
     |> Bonfire.UI.Me.SettingsSearchLive.assign_results(params["q"], :user)}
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
            scope: assigns(socket)[:scope]
          ]}
       ]
     )}
  end

  def handle_params(_, url, socket) when is_binary(url) do
    if String.contains?(url, "/settings/account") do
      {:noreply,
       assign(socket, page_title: l("Account"), selected_tab: "account", page_header_aside: nil)}
    else
      {:noreply, assign(socket, page_header_aside: nil)}
    end
  end

  def handle_event("validate", _params, socket) do
    {:noreply, socket}
  end

  # a `q` that isn't text (`?q[a]=b`) would crash `URI.encode_query/1`, so it searches for nothing
  defp account_search_path(term) when is_binary(term),
    do: Bonfire.UI.Me.SettingsSearchLive.search_path(:user, term)

  defp account_search_path(_term), do: Bonfire.UI.Me.SettingsSearchLive.search_path(:user, "")
end
