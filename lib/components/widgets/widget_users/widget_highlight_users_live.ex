defmodule Bonfire.UI.Me.WidgetHighlightUsersLive do
  use Bonfire.UI.Common.Web, :stateless_component

  declare_widget(l("Recently joined"),
    id: :recent_users,
    width: :narrow,
    skeleton: :people,
    description: l("New members")
  )

  prop widget_title, :string, default: nil

  # 1 hours
  @default_cache_ttl 1_000 * 60 * 60 * 1
  @doc "The newest local users guests may see, cached for an hour (also used by `Bonfire.UI.Me.WidgetIntroLive.people/1`). Pass `cache: :reset` to bust it."
  def list_users(opts \\ []) do
    Cache.maybe_apply_cached(
      &do_list_users/1,
      [
        paginate: [limit: 5]
      ],
      opts
      |> Keyword.put_new(:expire, @default_cache_ttl)
      # a failed load shows no one, instead of taking the page down
      |> Keyword.put(:guard, true)
      |> Keyword.put(:fallback, [])
    )
  end

  defp do_list_users(opts) do
    Bonfire.Me.Users.list_paginated(opts)
  end
end
