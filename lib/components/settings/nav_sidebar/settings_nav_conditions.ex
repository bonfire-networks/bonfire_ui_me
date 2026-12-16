defmodule Bonfire.UI.Me.SettingsNavConditions do
  @moduledoc """
  The viewer checks that link pages name with `if:` (see `Bonfire.Common.Settings.declare_settings_category/2`), the ones the hand-written settings sidebars put in each link's `:if`. The registry holds data only, so a declaration names one of these and `Bonfire.UI.Me.SettingsViewLive.nav_items/3` calls it with the viewer's context. Each returns a boolean: anything else hides the link.

  Also declares the links to pages outside this umbrella's path deps (FASP), which have no module here to declare them.
  """
  use Bonfire.Common.Utils

  Bonfire.Common.Settings.declare_settings_category(:integrations_fasp_used,
    name: l("Services we use"),
    parent: :integrations,
    link: "/fasp/services/used",
    scopes: [:instance],
    order: 1,
    if: {Bonfire.UI.Me.SettingsNavConditions, :fasp?}
  )

  Bonfire.Common.Settings.declare_settings_category(:integrations_fasp_provided,
    name: l("Services we provide"),
    parent: :integrations,
    link: "/fasp/services/provided",
    scopes: [:instance],
    order: 2,
    if: {Bonfire.UI.Me.SettingsNavConditions, :fasp?}
  )

  @doc "Whether the viewer is an organisation profile (a user carrying the shared_user mixin), for Team Profile."
  def shared_user?(context),
    do:
      module_enabled?(Bonfire.Me.SharedUsers, context) and
        Bonfire.Common.URIs.shared_user?(current_user(context)) == true

  @doc "Whether the viewer federates only with an allow-list, for their Federation allowlist."
  def allowlist_only_user?(context),
    do:
      extension_enabled?(:bonfire_federate_activitypub, context) and
        Bonfire.Federate.ActivityPub.allowlist_only?(current_user(context)) == true

  @doc "Whether the instance federates only with an allow-list."
  def allowlist_only?(_context), do: Bonfire.Federate.ActivityPub.allowlist_only?() == true

  @doc "Whether the viewer federates, for their Federation status."
  def federating_user?(context),
    do: Bonfire.Federate.ActivityPub.federating?(current_user(context)) == true

  @doc "Whether the instance federates."
  def federating?(_context), do: Bonfire.Federate.ActivityPub.federating?() == true

  @doc "Whether the viewer tries experimental features, for Extra settings."
  def experimental?(context),
    do:
      module_enabled?(Bonfire.Me.SharedUsers, context) and
        Settings.get(:experimental_features_enabled, false,
          context: context,
          name: l("Experimental Features"),
          description: l("Try features that work but are still being tested.")
        ) == true

  @doc "Whether this is a dev build, for Icons."
  def dev?(_context), do: Config.env() == :dev

  @doc "Whether FASP is on, for its services pages."
  def fasp?(context), do: extension_enabled?(:bonfire_fasp, context) == true
end
