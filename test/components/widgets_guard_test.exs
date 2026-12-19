defmodule Bonfire.UI.Me.WidgetsGuardTest do
  # widgets render inside the page's process, so a load that failed (eg. a query that timed out) gives a value the template renders as "nothing", not a crash. The cache keeps the failure for a few minutes (see `Bonfire.Common.CacheTest`, "with guard: true"); this checks what each loader gives meanwhile
  use ExUnit.Case, async: false

  alias Bonfire.Common.Cache
  alias Bonfire.UI.Me.WidgetUserStatusLive
  alias Bonfire.UI.Me.WidgetHighlightUsersLive

  @error {:error, %RuntimeError{message: "the query timed out"}}

  test "while a failed load is kept in the cache, the user status has nothing to show" do
    user = %{id: "01KGH756NGX58MX0M24G110TVM"}
    key = "widget_user_status:#{user.id}"
    on_exit(fn -> Cache.remove(key) end)
    Cache.put(key, @error, async: false)

    assert WidgetUserStatusLive.load(user) == nil
  end

  test "while a failed load is kept in the cache, there are no recently joined users" do
    key = "widget_highlight_users_guard:#{System.unique_integer([:positive])}"
    on_exit(fn -> Cache.remove(key) end)
    Cache.put(key, @error, async: false)

    assert WidgetHighlightUsersLive.list_users(cache_key: key) == []
  end

  test "while a failed load is kept in the cache, there are no moderators to show" do
    key = "widget_mods_guard:#{System.unique_integer([:positive])}"
    on_exit(fn -> Cache.remove(key) end)
    Cache.put(key, @error, async: false)

    assert Bonfire.UI.Me.WidgetModsLive.load(nil, cache_key: key) == []
  end
end
