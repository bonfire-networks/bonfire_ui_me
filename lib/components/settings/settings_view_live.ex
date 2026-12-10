defmodule Bonfire.UI.Me.SettingsViewLive do
  @moduledoc """
  A settings page generated from declarations: the settings declared in a category (`category:` of `Bonfire.Common.Settings.declare_and_get/4`) that may be stored at the page's scope, each rendered by `Bonfire.UI.Common.DeclaredSettingLive`. Reached through the `{#match _}` fallthrough of the user, account and instance settings dispatchers, at `/settings/<scope>/<category>`.

  Who may open it is the page's to decide: at instance scope `Bonfire.UI.Me.InstanceSettings` refuses the page before it renders. Each row then follows its own key (`in_category/3`): a row the viewer may only read shows its value without a control, and one they may not read is left out.

  Stateful so that its rows are worked out once per category, scope, locale and viewer (`update/2`), not again on every re-render, such as after each save. The locale is part of the key because the rows' labels are translated when worked out (as `Bonfire.UI.Common.NavModule.default_nav/0` keys its cache), and the viewer because rows follow their instance role. A role changed while the page is mounted is still not seen: the per-process `can?` cache would miss it too, so a remount picks up both.
  """
  use Bonfire.UI.Common.Web, :stateful_component

  prop category, :atom, required: true
  prop scope, :any, default: :user

  # set by `update/2`, with `assign` (not `assign_new`), so the data defaults don't stop it
  data computed_for, :any, default: nil
  data category_declaration, :list, default: []
  data rows, :list, default: []

  def update(assigns, socket) do
    socket = assign(socket, assigns)
    category = socket.assigns.category
    scope = socket.assigns[:scope] || :user
    key = {category, scope, Bonfire.Common.Localise.get_locale_id(), current_user_id(socket)}

    if socket.assigns[:computed_for] == key do
      {:ok, socket}
    else
      {:ok,
       assign(socket,
         computed_for: key,
         category_declaration: Bonfire.Common.ConfigSettingsRegistry.category(category),
         rows: Bonfire.Common.ConfigSettingsRegistry.in_category(category, scope, socket: socket)
       )}
    end
  end

  @doc "Whether a tab slug names a declared settings category (so the dispatchers render this page for it)."
  def category?(slug) when is_atom(slug) and not is_nil(slug),
    do: Map.has_key?(Bonfire.Common.ConfigSettingsRegistry.categories(), slug)

  def category?(_), do: false

  @doc """
  The declared categories with at least one setting a `scope` may store, as `{slug, name}` sorted by translated name, for the settings sidebars to link to their pages: a category with none would open an empty page.

      categories_at(:user)
      #=> [{:appearance, "Appearance"}, {:discussions, "Discussions"}, ...]
  """
  def categories_at(scope) do
    Bonfire.Common.ConfigSettingsRegistry.categories()
    |> Enum.filter(fn {slug, _declaration} ->
      Bonfire.Common.ConfigSettingsRegistry.category_has_rows?(slug, scope)
    end)
    |> Enum.map(fn {slug, declaration} -> {slug, declaration[:name]} end)
    |> Enum.sort_by(fn {_slug, name} -> to_string(name) end)
  end

  @doc "A declared category's name, translated, for a tab slug, to title its page; `nil` when the slug names no declared category."
  def get_title(slug) do
    slug = maybe_to_atom!(slug)
    if category?(slug), do: Bonfire.Common.ConfigSettingsRegistry.category(slug)[:name]
  end
end
