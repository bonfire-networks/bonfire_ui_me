defmodule Bonfire.UI.Me.SettingsSectionsLive do
  @moduledoc """
  The sections of a generated settings page (`Bonfire.Common.ConfigSettingsRegistry.in_page/3`), each a `<section>` under a heading, nested as deep as the categories go (it renders itself for the sections inside), the heading level following the depth. A category with a page of its own shows its heading, its description and a link to that page, and no rows.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop sections, :list, required: true
  prop scope, :any, default: :user
  # the `dom_id/1` of the row to highlight, if any
  prop highlight, :string, default: nil
  # the heading level of these sections
  prop level, :integer, default: 3

  # TODO: HTML has no heading past `h6`, so a section nested deeper keeps `h6` until it is decided what such a section uses
  def heading_tag(level), do: "h#{min(level, 6)}"
end
