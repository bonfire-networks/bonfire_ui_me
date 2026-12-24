defmodule Bonfire.UI.Me.CacheControlPlugTest do
  use Bonfire.UI.Me.ConnCase, async: false

  test "CacheControlPlug detects authentication from the session before user assigns exist" do
    conn =
      conn(user: "session-user-id", account: "session-account-id")
      |> Bonfire.UI.Common.CacheControlPlug.call(purgeable: false)

    assert get_resp_header(conn, "cache-control") == ["private, no-store"]
    assert conn.private[:plug_session_info] != nil
  end
end
