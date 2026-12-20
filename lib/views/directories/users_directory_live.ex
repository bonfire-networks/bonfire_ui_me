defmodule Bonfire.UI.Me.UsersDirectoryLive do
  use Bonfire.UI.Common.Web, :surface_live_view

  @guest_allowed_events ~w(load_more)

  # import Bonfire.UI.Me

  on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]}
  on_mount {__MODULE__, :require_known_instance}

  @doc """
  Looks up the instance of an `instance` path param (a host or an ID) and assigns it as `:instance`, before the view loads anything. A path with no instance is left alone; one that matches no instance we know (eg. made up by a bot, or a host we have never seen) is answered 404 with `Bonfire.Fail` `:not_found`, as `Bonfire.UI.Common.LivePlugs.RequireUidParams` does for bad IDs (not in `mount/3`, where errors become a redirect).
  """
  def on_mount(:require_known_instance, %{"instance" => instance}, _session, socket)
      when is_binary(instance) do
    instance =
      case uid(instance) do
        nil ->
          from_ok(maybe_apply(Bonfire.Federate.ActivityPub.Instances, :get_by_domain, [instance]))

        instance_id ->
          from_ok(maybe_apply(Bonfire.Federate.ActivityPub.Instances, :get_by_id, [instance_id]))
      end

    if id(instance) do
      {:cont, assign(socket, :instance, instance)}
    else
      raise Bonfire.Fail, :not_found
    end
  end

  def on_mount(:require_known_instance, _params, _session, socket), do: {:cont, socket}

  def mount(params, _session, socket) do
    current_user = current_user(socket)

    show_to =
      Bonfire.Common.Settings.declare_and_get(
        [
          category: :registration,
          name: l("Who can see the list of local users?"),
          scopes: [:instance],
          access: [read: :edit],
          type: {:enum, [:guests, :users, :admins]},
          labels: %{guests: l("Guests"), users: l("Users"), admins: l("Admins")}
        ],
        [Bonfire.UI.Me.UsersDirectoryLive, :show_to],
        :users
      )

    case check_directory_access!(show_to, socket) do
      :ok ->
        # already resolved by `on_mount(:require_known_instance, ...)` when the path has an instance
        instance = if params["instance"], do: e(assigns(socket), :instance, nil)

        instance_id = id(instance)

        {title, %{page_info: page_info, edges: edges}} =
          list_users(current_user, params, instance)

        is_guest? = is_nil(current_user)

        {:ok,
         assign(
           socket,
           page_title: title,
           page: "users",
           instance: instance,
           back: true,
           instance_id: instance_id,
           is_remote: not is_nil(instance_id),
           selected_tab: :users,
           is_guest?: is_guest?,
           search_placeholder: "Search users",
           users: edges,
           page_info: page_info
         )
         |> assign(Bonfire.UI.Common.GuestBoardLive.layout_assigns(is_guest?))}

      :disabled ->
        throw({:error, l("The user directory is disabled on this instance")})
    end
  end

  @doc """
  The gate for the directories that follow this view's `show_to` setting (this one and `Bonfire.UI.Me.InstancesDirectoryLive`), so both read `:guests`, `:users` and `:admins` the same way.

  Returns `:ok` when the viewer may see the directory, or `:disabled` when `show_to` is unset (`nil` or `false`) and the viewer is not an admin, leaving each view its own message. A signed-out viewer of a directory shown to `:users` or `:admins` gets `Bonfire.Fail.Auth` `:needs_login`, so they can sign in; a signed-in viewer refused by `:admins` gets `Bonfire.Fail` `:unauthorized`.

  ## Examples

      > check_directory_access!(:guests, socket)
      :ok
  """
  def check_directory_access!(show_to, socket) do
    signed_in? = not is_nil(current_user(socket) || current_account_id(socket))

    case show_to do
      :guests ->
        :ok

      # unset: admins only
      unset when unset in [nil, false] ->
        if directory_admin?(socket), do: :ok, else: :disabled

      _ when not signed_in? ->
        raise(Bonfire.Fail.Auth, :needs_login)

      :admins ->
        if directory_admin?(socket), do: :ok, else: raise(Bonfire.Fail, :unauthorized)

      # `:users`, and any other stored value
      _ ->
        :ok
    end
  end

  # the current-user query doesn't load `:instance_admin`, which `is_admin?/1` reads as false when unloaded
  defp directory_admin?(socket) do
    case current_account(socket) || current_account(current_user(socket)) do
      %Bonfire.Data.Identity.Account{} = account ->
        maybe_apply(
          Bonfire.Me.Accounts,
          :is_admin?,
          [repo().maybe_preload(account, :instance_admin)],
          fallback_return: nil
        ) == true

      _ ->
        false
    end
  end

  def handle_event("load_more", attrs, socket) do
    {_title, %{page_info: page_info, edges: edges}} =
      list_users(current_user(socket), attrs, e(assigns(socket), :instance_id, nil))

    {:noreply,
     assign_generic(socket,
       loaded: true,
       users: e(assigns(socket), :users, []) ++ edges,
       page_info: page_info
     )}
  end

  def list_users(current_user, params, instance \\ nil) do
    paginate =
      Bonfire.UI.Common.LiveHandlers.unwrap_namespaced_params(params, __MODULE__)
      |> debug

    if instance do
      {l("Instance directory: ") <> "#{e(instance, :display_hostname, nil)}",
       Bonfire.Me.Users.list_paginated(
         show: {:instance, id(instance)},
         current_user: current_user,
         paginate: paginate
       )}
    else
      count = Bonfire.Me.Users.maybe_count()

      title =
        if(count,
          do: l("Users directory (%{total})", total: count),
          else: l("Users directory")
        )

      {title,
       Bonfire.Me.Users.list_paginated(
         current_user: current_user,
         paginate: paginate
       )}
    end
    |> debug("listed users")
  end
end
