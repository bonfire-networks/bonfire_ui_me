defmodule Bonfire.UI.Me.SwitchUserViewLive.AccountUsersLive do
  use Bonfire.UI.Common.Web, :stateless_component
  # alias Bonfire.UI.Me.CreateUserLive

  prop current_account_users, :any
  prop max_users_per_account, :any, default: 4

  # keeps the create tiles past `max_users_per_account`, eg. for admins and moderators (see `Bonfire.Me.Users.can_exceed_max_per_account?/2`)
  prop can_exceed_max_users?, :boolean, default: false
  prop go, :any
  prop active_user_id, :any, default: nil
end
