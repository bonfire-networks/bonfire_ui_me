defmodule Bonfire.UI.Me.SettingsViewsLive.PruneRemoteLive do
  @moduledoc """
  The instance settings tab for pruning old copies of other instances' posts: `Bonfire.UI.Social.BulkDeleteLive` with scope `:remote`, for those who may delete on the instance (`can?(user, :delete, :instance)`, which is also what the tab's access declares, so others are not shown it and cannot open it).

  Limitations: nothing is shown when the social UI extension is not installed.
  """
  use Bonfire.UI.Common.Web, :stateful_component

  Bonfire.Common.Settings.declare_settings_category(:federation_prune_remote,
    name: l("Prune remote content"),
    parent: :federation,
    link: "/settings/instance/prune_remote",
    scopes: [:instance],
    order: 5,
    access: [edit: :delete]
  )

  Settings.declare_instance_tab(:prune_remote, access: [edit: :delete])

  def update(assigns, socket), do: {:ok, assign(socket, assigns)}
end
