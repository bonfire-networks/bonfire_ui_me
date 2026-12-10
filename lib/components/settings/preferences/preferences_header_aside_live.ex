defmodule Bonfire.UI.Me.SettingsLive.PreferencesHeaderAsideLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop scope, :atom, default: nil
  prop selected_tab, :any, default: "preferences"
  prop id, :any, default: nil

  @doc """
  Whether the switcher links to `scope` for this tab. A generated page (a declared category, see `Bonfire.UI.Me.SettingsViewLive`) is linked only at scopes where it has rows, so the switcher never leads to an empty page; hand-written tabs always link, as they decide what each scope shows.

  ## Examples

      > scope_link?("registration", :user)
      false
  """
  def scope_link?(selected_tab, scope) do
    slug = maybe_to_atom!(selected_tab)

    if Bonfire.UI.Me.SettingsViewLive.category?(slug),
      do: Bonfire.Common.ConfigSettingsRegistry.category_has_rows?(slug, scope),
      else: true
  end
end
