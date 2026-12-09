defmodule Bonfire.UI.Me.ExtensionSettingsLive do
  use Bonfire.UI.Common.Web, :stateful_component
  import Bonfire.Common.Extensions

  prop extension, :any, required: true
  prop scope, :atom, default: nil
  prop dep, :map, default: nil

  # set by `update/2`: the keys the extension declares, as `ConfigSettingsRegistry.in_app/3` gives them
  data rows, :list, default: []

  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)

    {:ok,
     socket
     |> assign(prepare(assigns(socket)))}
  end

  # def render(assigns) do
  #   assigns
  #   |> assign(prepare())
  #   |> render_sface()
  # end

  def prepare(assigns) do
    if socket_connected?(assigns) do
      # Access directly from assigns
      extension = assigns.extension
      scoped = Bonfire.Common.Settings.LiveHandler.scoped(assigns[:scope], assigns[:__context__])

      if assigns[:scope] == :instance and
           Bonfire.Common.Settings.can_configure_instance?(assigns[:__context__]) != true do
        raise Bonfire.Fail, :unauthorized
      else
        all_extensions = Bonfire.Common.Extensions.all_deps()
        dep = find_dep_by_app_name(all_extensions, extension)

        [
          page_title: "Extension",
          dep: Map.put(dep || %{}, :extra, Bonfire.Common.ExtensionModule.extension(extension)),
          scoped: scoped,
          rows: declared_rows(extension, assigns)
        ]
      end
    else
      [
        page_title: l("Loading..."),
        dep: %{},
        scoped: nil,
        rows: []
      ]
    end
  end

  # every key the extension declares that the scope may store, with or without a category, as the rows of a generated page
  defp declared_rows(extension, assigns) do
    if extension_enabled?(extension, assigns[:__context__]) do
      Bonfire.Common.ConfigSettingsRegistry.in_app(extension, assigns[:scope] || :user,
        current_user: current_user(assigns[:__context__]),
        current_account: current_account(assigns[:__context__])
      )
    else
      []
    end
  end

  def find_dep_by_app_name(deps, app_name) do
    Enum.find(deps, fn %{app: app} -> app == app_name end)
  end

  @doc """
  Whether a settings component shows on the settings page of `scope`. By default a component of a scope also shows on the pages of the scopes above it (a user setting on the account and instance pages, where it sets their default). A component declared with `only_scope:` (a scope or a list of them) shows only on those pages, for sections that are about the person viewing them rather than a setting with a default, such as their memberships.
  """
  def visible_in_scope?(widget, scope) do
    case e(widget, :only_scope, nil) do
      nil ->
        widget_scope = e(widget, :scope, :user)

        allowed =
          case scope do
            :instance -> [:user, :account, :instance]
            :account -> [:user, :account]
            _ -> [:user]
          end

        widget_scope in allowed

      only ->
        to_string(scope || :user) in Enum.map(List.wrap(only), &to_string/1)
    end
  end
end
