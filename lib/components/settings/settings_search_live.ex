defmodule Bonfire.UI.Me.SettingsSearchLive do
  @moduledoc """
  The results of a settings search (`Bonfire.Common.ConfigSettingsRegistry.search/3`), at `/settings/<scope>/search?q=<term>`: each declared setting or category that matches, with its name, description and category path, linking to where it is set.

  Who may open the page is the page's to decide (at instance scope `Bonfire.UI.Me.InstanceSettingsLive` opens it to whoever may open any instance settings tab); which results show is `search/3`'s, which keeps an instance result only for a viewer who may read or change it.

  Stateful so that its results are worked out once per term, scope, locale and viewer (`update/2`), as `Bonfire.UI.Me.SettingsViewLive` does for its rows.
  """
  use Bonfire.UI.Common.Web, :stateful_component

  prop term, :string, default: nil
  prop scope, :any, default: :user

  # set by `update/2`, with `assign` (not `assign_new`), so the data defaults don't stop it
  data computed_for, :any, default: nil
  data results, :list, default: []
  data show_registry_link, :boolean, default: false

  def update(assigns, socket) do
    socket = assign(socket, assigns)
    # `?q[a]=b` makes the term a map, and `search/3` and the input only take text
    socket = if is_binary(socket.assigns[:term]), do: socket, else: assign(socket, term: nil)
    term = socket.assigns[:term] || ""
    scope = socket.assigns[:scope] || :user
    key = {term, scope, Bonfire.Common.Localise.get_locale_id(), current_user_id(socket)}

    if socket.assigns[:computed_for] == key do
      {:ok, socket}
    else
      {:ok,
       assign(socket,
         computed_for: key,
         results:
           Bonfire.Common.ConfigSettingsRegistry.search(term, scope, socket: socket)
           |> Enum.map(&Map.put(&1, :path, result_path(&1, scope))),
         show_registry_link: registry_link?(scope, socket)
       )}
    end
  end

  # the term lives in the URL, so the results can be linked to and the back button returns to them
  def handle_event("search", %{"q" => term}, socket) do
    # replace, so each keystroke doesn't add a back-button step
    {:noreply, patch_to(socket, search_path(socket.assigns[:scope], term), replace: true)}
  end

  # the empty state's way on, only for a viewer the registry page would let in (decided 7 December 2026)
  defp registry_link?(:instance, socket),
    do: Bonfire.UI.Me.InstanceSettings.access(socket, "config_settings_registry") != nil

  defp registry_link?(_scope, _socket), do: true

  @doc """
  The path of the search results for `term` at `scope`.

      iex> search_path(:instance, "nest depth")
      "/settings/instance/search?q=nest+depth"
  """
  def search_path(scope, term), do: "/settings/#{scope}/search?" <> URI.encode_query(q: term)

  @doc """
  Where a result is set: its category's page, scrolled to the setting's row; the page alone when the page draws no row for the setting (its type has no control yet, see `Bonfire.UI.Common.DeclaredSettingLive.widget/1`); for a setting whose category has no page (none, or one nobody declares), the page of the extension that declares it (`/settings/<scope>/<app>`), the same way; `nil` when the setting has no declaring app either.

      iex> keys = [:bonfire, :ui, :thread, :max_visual_depth]
      iex> result_path(%{kind: :setting, keys: keys, category: nil, app: :bonfire_files}, :instance) ==
      ...>   "/settings/instance/bonfire_files#" <> Bonfire.UI.Common.DeclaredSettingLive.dom_id(keys)
      true

      iex> result_path(%{kind: :category, category: :discussions}, :user)
      "/settings/user/discussions"

      iex> keys = [:bonfire, :ui, :thread, :max_visual_depth]
      iex> result_path(%{kind: :setting, keys: keys, category: :discussions}, :user) ==
      ...>   "/settings/user/discussions#" <> Bonfire.UI.Common.DeclaredSettingLive.dom_id(keys)
      true

      iex> result_path(%{kind: :setting, keys: [:bonfire, :ui, :theme, :instance_name], category: :identity}, :instance)
      "/settings/instance/identity"

      iex> result_path(%{kind: :setting, keys: [:bonfire_common, :x], category: :not_a_declared_category}, :instance)
      nil

      iex> result_path(%{kind: :setting, keys: [:bonfire_common, :x], category: nil}, :instance)
      nil
  """
  # only a declared category has a generated page (decided 7 December 2026, after review); a setting without one is on the page of the extension that declares it
  def result_path(%{category: category} = result, scope) do
    if Bonfire.UI.Me.SettingsViewLive.category?(category),
      do: category_path(result, scope),
      else: app_path(result, scope)
  end

  def result_path(_result, _scope), do: nil

  defp category_path(%{kind: :category, category: category}, scope),
    do: "/settings/#{scope}/#{category}"

  defp category_path(%{keys: keys, category: category}, scope),
    do: with_row("/settings/#{scope}/#{category}", keys)

  defp app_path(%{kind: :setting, keys: keys, app: app}, scope) when not is_nil(app),
    do: with_row("/settings/#{scope}/#{app}", keys)

  defp app_path(_result, _scope), do: nil

  # a row only exists for a type with a control, so the others link to the page they will be set on (decided 8 December 2026)
  defp with_row(path, keys) do
    if row?(keys),
      do: "#{path}##{Bonfire.UI.Common.DeclaredSettingLive.dom_id(keys)}",
      else: path
  end

  defp row?(keys) do
    declaration = Bonfire.Common.ConfigSettingsRegistry.declaration(keys) || []
    Bonfire.UI.Common.DeclaredSettingLive.widget(declaration[:type]) != nil
  end
end
