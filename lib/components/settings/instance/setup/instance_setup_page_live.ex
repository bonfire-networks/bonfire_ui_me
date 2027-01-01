defmodule Bonfire.UI.Me.InstanceSetupPageLive do
  @moduledoc """
  What the pages of setting up a new instance (`Bonfire.UI.Me.InstanceSetupLive` and the ones after it) are drawn on: one column, on a tint of the instance's colour, so that picking a colour changes the whole place.

  Everything in it that is drawn in the page's background colour (`base-100`) takes the tint too, eg. the edge around the icon.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop id, :string, required: true

  slot default, required: true

  # as text, as a value set in config can be an atom
  defp accent(context),
    do:
      to_string(Bonfire.UI.Me.SiteStudioLive.instance_setting(context, [:ui, :theme, :accent]))
end
