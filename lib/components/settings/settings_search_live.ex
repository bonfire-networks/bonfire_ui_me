# TODO: move to bonfire_ui_common, with the ui_me dispatchers and sidebars calling into it, and its tests with it
defmodule Bonfire.UI.Me.SettingsSearchLive do
  @moduledoc """
  The results of a settings search (`Bonfire.Common.ConfigSettingsRegistry.search/3`), at `/settings/<scope>/search?q=<term>`: each declared setting or category that matches, with its name, description and category path, linking to where it is set.

  Who may open the page is the page's to decide (at instance scope `Bonfire.UI.Me.InstanceSettingsLive` opens it to whoever may open any instance settings tab); which results show is `search/3`'s, which keeps an instance result only for a viewer who may read or change it.

  Stateful so that its results are worked out once per term, scope, locale and viewer (`update/2`), as `Bonfire.UI.Me.SettingsViewLive` does for its rows.
  """
  use Bonfire.UI.Common.Web, :stateful_component

  prop term, :string, default: nil
  prop scope, :any, default: :user

  @doc "What the one search of the page found (`assign_results/3`), before narrowing."
  prop found, :list, default: []

  # set by `update/2`, with `assign` (not `assign_new`), so the data defaults don't stop it
  data computed_for, :any, default: nil
  # the slug of the page the results are narrowed to, if any (`handle_event("narrow", ...)`)
  data search_in, :any, default: nil
  data results, :list, default: []
  # the results with no row of their own, shown as links
  data links, :list, default: []
  # the category results, shown as links above the rows
  data category_links, :list, default: []
  # `{heading, rows}` for each page whose matching settings show as their real rows
  data groups, :list, default: []
  data show_registry_link, :boolean, default: false
  data show_tabs, :boolean, default: false

  @doc "How the settings found show: as their real rows only when narrowed to one page (`:narrowed`), always (`:always`), or only as links (`:never`)."
  def show_forms(socket_or_context) do
    require Bonfire.Common.Settings

    Bonfire.Common.Settings.declare_and_get(
      [
        category: :interface,
        order: 4,
        name: l("Settings shown in search results"),
        description:
          l(
            "Whether a setting found by a search shows its own control, or only a link to where it is set"
          ),
        scopes: [:user, :instance],
        type: {:enum, [:narrowed, :always, :never]},
        labels: %{
          narrowed: l("Controls when narrowed to one page"),
          always: l("Controls always"),
          never: l("Links only")
        }
      ],
      [Bonfire.UI.Me.SettingsSearchLive, :show_forms],
      :narrowed,
      socket_or_context
    )
    |> to_string()
    |> case do
      "always" -> :always
      "never" -> :never
      _ -> :narrowed
    end
  end

  def update(assigns, socket) do
    socket = assign(socket, assigns)
    # `?q[a]=b` makes the term a map, and `search/3` and the input only take text
    socket = if is_binary(socket.assigns[:term]), do: socket, else: assign(socket, term: nil)
    # another term is another search, so what it was narrowed to no longer applies
    term = socket.assigns[:term]

    socket =
      case socket.assigns[:computed_for] do
        {previous_term, _, _, _, _} when previous_term != term ->
          assign(socket, search_in: nil)

        _ ->
          socket
      end

    {:ok, narrow_results(socket)}
  end

  # narrowing is the component's own state: the sidebar's page links (and "Show all") send this event to it, so no URL changes and nothing outside it renders again
  def handle_event("narrow", params, socket) do
    slug = if is_binary(params["in"]) and params["in"] != "", do: params["in"]
    {:noreply, socket |> assign(search_in: slug) |> narrow_results()}
  end

  defp narrow_results(socket) do
    term = socket.assigns[:term] || ""
    scope = socket.assigns[:scope] || :user
    found = socket.assigns[:found] || []
    narrowed_to = in_slug(socket.assigns[:search_in]) || only_page(found)

    key =
      {term, narrowed_to, scope, Bonfire.Common.Localise.get_locale_id(), current_user_id(socket)}

    if socket.assigns[:computed_for] == key do
      socket
    else
      results =
        found
        |> Bonfire.Common.ConfigSettingsRegistry.within_category(narrowed_to)
        |> Enum.map(&Map.put(&1, :path, result_path(&1, scope)))

      groups =
        if results != [] and show_rows?(show_forms(assigns(socket)[:__context__]), narrowed_to),
          do: row_groups(results, scope, socket),
          else: []

      shown = groups |> Enum.flat_map(fn {_heading, rows} -> Enum.map(rows, &elem(&1, 0)) end)

      {category_links, links} =
        results
        |> Enum.reject(&(&1[:keys] in shown and &1[:keys] != nil))
        |> Enum.split_with(&(&1.kind == :category))

      assign(socket,
        computed_for: key,
        results: results,
        groups: groups,
        category_links: category_links,
        links: links,
        show_registry_link: registry_link?(scope, socket),
        # someone who may open instance settings can search either scope from here
        show_tabs: Bonfire.UI.Me.InstanceSettings.any_access?(socket)
      )
    end
  end

  # the nav page that holds every result, if there is one: the second category of a result's path, or its only one. A result with no path (a key without a category) has no page, so a search that finds one isn't narrowed.
  defp only_page(found) do
    pages =
      found
      |> Enum.map(fn result ->
        case result[:category_path] do
          [{root, _}] -> root
          [_, {page, _} | _] -> page
          _ -> nil
        end
      end)
      |> Enum.uniq()

    case pages do
      [page] when page != nil -> page
      _ -> nil
    end
  end

  defp show_rows?(:always, _narrowed_to), do: true
  defp show_rows?(:narrowed, narrowed_to), do: narrowed_to != nil
  defp show_rows?(_never, _narrowed_to), do: false

  # the settings found that have a control, as the rows their page draws (`in_category/3`, `in_app/3`), grouped by where they are set and headed by the names of their category path
  defp row_groups(results, scope, socket) do
    results
    |> Enum.filter(&(&1.kind == :setting and row?(&1.keys)))
    |> Enum.group_by(&row_source/1)
    |> Enum.map(fn {source, found} ->
      keys_found = Enum.map(found, & &1.keys)

      rows =
        source
        |> source_rows(scope, socket)
        |> Enum.filter(fn {keys, _declaration, _access} -> keys in keys_found end)

      {heading(hd(found)), rows}
    end)
    |> Enum.reject(fn {_heading, rows} -> rows == [] end)
    |> Enum.sort_by(fn {heading, _rows} -> heading end)
  end

  defp row_source(%{category: category, app: app}) do
    if Bonfire.UI.Me.SettingsViewLive.category?(category),
      do: {:category, category},
      else: {:app, app}
  end

  defp source_rows({:category, category}, scope, socket),
    do: Bonfire.Common.ConfigSettingsRegistry.in_category(category, scope, socket: socket)

  defp source_rows({:app, app}, scope, socket),
    do: Bonfire.Common.ConfigSettingsRegistry.in_app(app, scope, socket: socket)

  defp heading(%{category_path: path}) when path not in [nil, []],
    do: Enum.map_join(path, " › ", &elem(&1, 1))

  defp heading(%{app: app}), do: to_string(app)

  # the slug of a declared category, from the text of the URL (an unknown one narrows to nothing, rather than making a new atom)
  defp in_slug(slug) when is_atom(slug), do: slug

  defp in_slug(slug) when is_binary(slug) and slug != "" do
    Enum.find(
      Map.keys(Bonfire.Common.ConfigSettingsRegistry.category_tree()),
      &(to_string(&1) == slug)
    ) ||
      :__no_such_category__
  end

  defp in_slug(_), do: nil

  @doc "What the settings sidebars need to show the nav filtered by a search: whether one is on, and its term. Not the page it is narrowed to, so the nav is the same whatever `in` is."
  def nav_assigns(context) do
    term = current_term(context)
    [searching: term != "", search_term: term]
  end

  @doc "The page links of a sidebar while a term is searched: only those holding a result, which `assign_results/3` put in the context."
  def filter_nav(links, context) do
    if current_term(context) == "" do
      links
    else
      found = e(context, :settings_search_categories, [])
      Enum.filter(links, fn {slug, _name} -> slug in found end)
    end
  end

  @doc """
  The one search of a results page, for a view's `handle_params`: puts the results in `search_results` for the page to narrow, and the categories that hold one in the context for the sidebars. A patch that keeps the term (only `in` changed) keeps what was found and searches no more.
  """
  def assign_results(socket, term, scope) do
    term = if is_binary(term), do: term, else: ""
    searched_for = {term, scope, Bonfire.Common.Localise.get_locale_id(), current_user_id(socket)}

    if assigns(socket)[:search_results_for] == searched_for do
      socket
    else
      found = Bonfire.Common.ConfigSettingsRegistry.search(term, scope, socket: socket)

      categories =
        found
        |> Enum.map(& &1.category)
        |> Enum.reject(&is_nil/1)
        |> Enum.uniq()

      socket
      |> assign(search_results: found, search_results_for: searched_for)
      |> Bonfire.UI.Common.assign_global(settings_search_categories: categories)
    end
  end

  # the empty state's way on, only for a viewer the registry page would let in
  defp registry_link?(:instance, socket),
    do: Bonfire.UI.Me.InstanceSettings.access(socket, "config_settings_registry") != nil

  defp registry_link?(_scope, _socket), do: true

  @doc "The term in the URL of the results page, for the sidebar's input to show; `\"\"` anywhere else, or when `q` isn't text."
  def current_term(context) do
    params = e(context, :current_params, nil)

    case {e(context, :current_url, nil), is_map(params) && params["q"]} do
      {"/settings/" <> rest, term} when is_binary(term) ->
        if String.split(rest, "/") |> Enum.at(1) == "search", do: term, else: ""

      _ ->
        ""
    end
  end

  @doc """
  The path of the search results for `term` at `scope`.

      iex> search_path(:instance, "nest depth")
      "/settings/instance/search?q=nest+depth"
  """
  def search_path(scope, term), do: "/settings/#{scope}/search?" <> URI.encode_query(q: term)

  @doc """
  Where a result is set: its category's page, scrolled to the setting's row; the page alone when the page draws no row for the setting (eg. an image edited by hand, see `Bonfire.UI.Common.DeclaredSettingLive.row_widget/1`); for a setting whose category has no page (none, or one nobody declares), the page of the extension that declares it (`/settings/<scope>/<app>`), the same way; `nil` when the setting has no declaring app either.

      iex> keys = [:bonfire, :ui, :thread, :max_visual_depth]
      iex> result_path(%{kind: :setting, keys: keys, category: nil, app: :bonfire_files}, :instance) ==
      ...>   "/settings/instance/bonfire_files?highlight=" <> Bonfire.UI.Common.DeclaredSettingLive.dom_id(keys) <> "#highlighted"
      true

      iex> result_path(%{kind: :category, category: :discussions}, :user)
      "/settings/user/discussions"

      iex> keys = [:bonfire, :ui, :thread, :max_visual_depth]
      iex> result_path(%{kind: :setting, keys: keys, category: :discussions}, :user) ==
      ...>   "/settings/user/discussions?highlight=" <> Bonfire.UI.Common.DeclaredSettingLive.dom_id(keys) <> "#highlighted"
      true

      iex> result_path(%{kind: :setting, keys: [:bonfire, :ui, :auth, :logo], category: :identity}, :instance)
      "/settings/instance/identity"

      iex> result_path(%{kind: :setting, keys: [:bonfire_common, :x], category: :not_a_declared_category}, :instance)
      nil

      iex> result_path(%{kind: :setting, keys: [:bonfire_common, :x], category: nil}, :instance)
      nil
  """
  # only a declared category has a generated page; a setting without one is on the page of the extension that declares it
  def result_path(%{category: category} = result, scope) do
    if Bonfire.UI.Me.SettingsViewLive.category?(category),
      do: category_path(result, scope),
      else: app_path(result, scope)
  end

  def result_path(_result, _scope), do: nil

  # a group shows on its page, as a section with its slug as id (`Bonfire.Common.ConfigSettingsRegistry.page_of/3`)
  defp category_path(%{kind: :category, category: category}, scope) do
    case Bonfire.Common.ConfigSettingsRegistry.page_of(category) do
      page when page in [nil, category] -> "/settings/#{scope}/#{category}"
      page -> "/settings/#{scope}/#{page}##{category}"
    end
  end

  defp category_path(%{keys: keys, category: category}, scope),
    do:
      with_row(
        "/settings/#{scope}/#{Bonfire.Common.ConfigSettingsRegistry.page_of(category) || category}",
        keys
      )

  defp app_path(%{kind: :setting, keys: keys, app: app}, scope) when not is_nil(app),
    do: with_row("/settings/#{scope}/#{app}", keys)

  defp app_path(_result, _scope), do: nil

  # a setting with no row on its page (one the registry doesn't declare, or an image edited by hand) links to the page alone
  defp with_row(path, keys) do
    if row?(keys),
      do: "#{path}?highlight=#{Bonfire.UI.Common.DeclaredSettingLive.dom_id(keys)}#highlighted",
      else: path
  end

  defp row?(keys) do
    case Bonfire.Common.ConfigSettingsRegistry.declaration(keys) do
      nil -> false
      declaration -> Bonfire.UI.Common.DeclaredSettingLive.row_widget(declaration) != nil
    end
  end
end
