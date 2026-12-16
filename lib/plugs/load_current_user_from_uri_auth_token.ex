defmodule Bonfire.UI.Me.Plugs.LoadCurrentUserFromURIAuthToken do
  @moduledoc """
  Sets `current_user` for routes that feed readers and downloads fetch, from whichever of these comes first, and skips the other: a valid `?token=` (`Bonfire.Me.Auth.URIAuthToken`, which needs no session, so none is read), else the session as `Bonfire.UI.Me.Plugs.LoadCurrentUser` does (which does not look at the token). A token that is not valid for the route, or was rotated, is ignored, so the request gets the session's answer, or a guest's.

  The token is for the name given by the `feed:` option, else by the route's `:feed_name` param (`"local"` for a route with none). With a `scope_param:` option (a route param name, eg. `"id"` or `"param"`), it must also have been signed for that param's value, so it works on one subject's or object's URL only; a route without that param needs a token with no scope.

  Put it in the router's pipeline before `Bonfire.UI.Common.CacheControlPlug`, which marks the response private when a user is set.

  Limitations: the token is in the URL, so it shows in the access logs of whatever serves it. It loads the user and its settings (one query), as the session path does.
  """
  use Bonfire.UI.Common.Web, :plug

  alias Bonfire.Me.Auth.URIAuthToken

  def init(opts), do: opts

  # a user is already set
  def call(%{assigns: %{current_user: %{id: _}}} = conn, _opts), do: conn

  def call(conn, opts) do
    conn = Plug.Conn.fetch_query_params(conn)

    with token when is_binary(token) <- conn.query_params["token"],
         %{} = user <- URIAuthToken.load_user(token, feed(conn, opts), scope(conn, opts)) do
      conn
      |> assign(:current_user, user)
      |> assign(:current_account, e(user, :account, nil))
    else
      _ -> Bonfire.UI.Me.Plugs.LoadCurrentUser.call(conn, opts)
    end
  end

  defp scope(conn, opts), do: opts[:scope_param] && conn.path_params[opts[:scope_param]]

  defp feed(conn, opts), do: opts[:feed] || conn.path_params["feed_name"] || "local"
end
