# TODO: move to bonfire_ui_common, with the ui_me dispatchers and sidebars calling into it, and its tests with it
defmodule Bonfire.UI.Me.SettingsSearch.LiveHandler do
  @moduledoc "Searching settings as you type: the sidebar's search form sends `Bonfire.UI.Me.SettingsSearch:search` on change, and the settings page it is on patches to the results for the term."
  use Bonfire.UI.Common.Web, :live_handler

  def handle_event("search", %{"q" => term}, socket) when is_binary(term) do
    # the instance settings page searches instance settings, any other settings page the member's own
    scope = if assigns(socket)[:scope] == :instance, do: :instance, else: :user

    if String.trim(term) != "" do
      # replace, so each keystroke doesn't add a back-button step
      {:noreply,
       patch_to(socket, Bonfire.UI.Me.SettingsSearchLive.search_path(scope, term), replace: true)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("search", _params, socket), do: {:noreply, socket}
end
