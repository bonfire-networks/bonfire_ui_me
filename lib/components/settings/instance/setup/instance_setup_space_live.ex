defmodule Bonfire.UI.Me.InstanceSetupSpaceLive do
  @moduledoc "The instance as people will recognise it, with its banner, icon and name, on the last page of setting it up (`Bonfire.UI.Me.InstanceSetupInviteLive`). Laid out as where they were chosen (`Bonfire.UI.Me.InstanceSetupLookLive`)."
  use Bonfire.UI.Common.Web, :stateless_component

  prop name, :string, required: true
  prop banner, :string, default: nil
  prop icon, :string, default: nil
end
