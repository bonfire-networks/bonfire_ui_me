defmodule Bonfire.UI.Me.SafetyFiltersLive do
  @moduledoc """
  The keyword filters (hide completely, hide behind a warning) on the Safety page: one row of that generated page, where the hand-written page had them.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  Settings.declare_key([:activity_pub, :mrf_keyword],
    category: :safety_filters,
    order: 1,
    name: l("Filter keywords"),
    scopes: [:user, :instance],
    component: __MODULE__
  )

  prop scope, :any, default: nil
end
