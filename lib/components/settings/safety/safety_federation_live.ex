defmodule Bonfire.UI.Me.SafetyFederationLive do
  @moduledoc """
  A member's federation mode on the Safety page, with the notices about Archipelago mode and federation status that go with it: one row of that generated page, where the hand-written page had them.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  # The Safety page, generated from its declarations since 15 December 2026: one page at both scopes, where there were "My safety settings" and "Safety defaults"; its groups are child categories, so each shows as a headed section
  Settings.declare_settings_category(:safety,
    name: l("Safety"),
    parent: :privacy_safety,
    order: 1
  )

  Settings.declare_settings_category(:safety_federation,
    name: l("Federation"),
    parent: :safety,
    order: 1
  )

  # apart from federation, so that heading goes when the instance doesn't federate, while these still matter
  Settings.declare_settings_category(:safety_discovery,
    name: l("Discovery"),
    parent: :safety,
    order: 2
  )

  Settings.declare_settings_category(:safety_flags, name: l("Flags"), parent: :safety, order: 3)

  Settings.declare_settings_category(:safety_wellbeing,
    name: l("Wellbeing"),
    parent: :safety,
    order: 4
  )

  Settings.declare_settings_category(:safety_filters,
    name: l("Filters"),
    parent: :safety,
    order: 5
  )

  Settings.declare_key([:activity_pub, :user_federating],
    category: :safety_federation,
    order: 1,
    name: l("Enable federation?"),
    scopes: [:user],
    if: {Bonfire.UI.Me.SafetyFederationLive, :federation_on?},
    component: __MODULE__
  )

  prop scope, :any, default: nil

  @doc "Whether the instance federates at all, even by hand: with federation off there is no mode to choose, so the row is left out."
  def federation_on?(context),
    do:
      module_enabled?(Bonfire.Federate.ActivityPub, context) == true and
        ActivityPub.Config.federating?() != false

  @doc "Whether to show a setting that only matters while federating: always to admins at instance scope, and to members only when the instance federates."
  def relevant?(%{settings_scope: :instance}), do: true
  def relevant?(context), do: federation_on?(context)
end
