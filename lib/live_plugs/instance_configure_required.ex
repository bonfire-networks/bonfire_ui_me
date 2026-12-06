defmodule Bonfire.UI.Me.LivePlugs.InstanceConfigureRequired do
  @moduledoc """
  Halts unless the current account may configure the instance (`Bonfire.Common.Settings.can_configure_instance?/1`), for the live connection, which doesn't re-run plugs. Route it behind the plug of the same name as well, which guards the first page load.

  Checks only once connected, as `Bonfire.UI.Me.LivePlugs.AdminRequired` reasons: a disconnected mount runs inside the HTTP request, which has already passed the plug (and during the loading screen the user isn't loaded yet).
  """

  use Bonfire.UI.Common.Web, :live_plug

  @behaviour Bonfire.UI.Common.LivePlugModule

  def on_mount(:default, params, session, socket) do
    with {:ok, socket} <- mount(params, session, socket) do
      {:cont, socket}
    end
  end

  def mount(params \\ nil, session \\ nil, socket)

  def mount(
        _params,
        _session,
        %{assigns: %{__loading_screen__: true, current_user_id: id}} = socket
      )
      when is_binary(id),
      do: {:ok, socket}

  # the disconnected render runs inside the HTTP request, which the plug of the same name has just checked (the site design preview reloads after every save)
  def mount(_params, _session, %{transport_pid: nil} = socket), do: {:ok, socket}

  def mount(_params, session, socket) do
    # an account-only session has no current user to find the account through: load it from the session, as `AdminRequired` does
    if is_nil(current_account_id(socket)) and is_map(session),
      do: Bonfire.UI.Me.LivePlugs.LoadCurrentAccount.mount(session, socket) ~> check(),
      else: check(socket)
  end

  defp check(socket) do
    if Bonfire.Common.Settings.can_configure_instance?(socket) do
      {:ok, socket}
    else
      {:halt,
       socket
       |> assign_flash(
         :error,
         l("That page is only accessible to people who can configure this instance.")
       )
       |> redirect_to(path(:home))}
    end
  end
end
