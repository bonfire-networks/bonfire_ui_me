defmodule Bonfire.UI.Me.SwitchUserLive do
  use Bonfire.UI.Common.Web, :surface_live_view_child

  on_mount {LivePlugs,
            [
              Bonfire.UI.Me.LivePlugs.AccountRequired,
              Bonfire.UI.Me.LivePlugs.LoadCurrentAccountUsers
            ]}

  def mount(_, _, socket) do
    a = assigns(socket)
    active_user_id = current_user_id(socket) || a[:current_user_id]
    account = current_account(socket)

    all_users =
      case account do
        %{} = account -> Bonfire.Me.Users.by_account!(account)
        _ -> a[:current_account_users] || []
      end

    active_user =
      current_user(socket) ||
        Enum.find(all_users, fn u -> id(u) == active_user_id end)

    max_users_per_account =
      Config.get(
        [Bonfire.Me.Users, :max_per_account],
        4,
        :bonfire_me
      )

    # only checked at the cap, since it can cost a permission check per profile
    can_exceed_max_users? =
      is_struct(account) and length(all_users) >= max_users_per_account and
        Bonfire.Me.Users.can_exceed_max_per_account?(account,
          current_user: current_user(socket),
          account_users: all_users
        )

    {:ok,
     assign(
       socket,
       current_user: nil,
       current_account_users: all_users,
       active_user: active_user,
       active_user_id: id(active_user) || active_user_id,
       without_sidebar: true,
       no_header: true,
       hide_mobile_dock: true,
       without_secondary_widgets: true,
       go: Map.get(a, :go, ""),
       page_title: l("Switch user profile"),
       max_users_per_account: max_users_per_account,
       can_exceed_max_users?: can_exceed_max_users?
     )}
  end
end
