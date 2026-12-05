defmodule Bonfire.UI.Me.InstancesDirectoryLive do
  use Bonfire.UI.Common.Web, :surface_live_view

  @guest_allowed_events ~w(load_more)

  alias Bonfire.Federate.ActivityPub.Instances

  on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]}

  def mount(params, _session, socket) do
    current_user = current_user(socket)

    show_to =
      Bonfire.Common.Settings.get(
        [Bonfire.UI.Me.UsersDirectoryLive, :show_to],
        :users
      )

    if show_to ||
         maybe_apply(Bonfire.Me.Accounts, :is_admin?, [assigns(socket)[:__context__]],
           fallback_return: nil
         ) == true do
      if (show_to == :guests or current_user) || current_account_id(socket) do
        %{instances: instances, instances_metadata: instances_metadata, page_info: page_info} =
          list_instances(
            Bonfire.UI.Common.LiveHandlers.unwrap_namespaced_params(params, __MODULE__)
          )

        {:ok,
         assign(
           socket,
           page_title: l("Known fediverse instances"),
           page: "known_instances",
           selected_tab: :instances,
           instances: instances,
           instances_metadata: instances_metadata,
           page_info: page_info
         )}
      else
        raise(Bonfire.Fail.Auth, :needs_login)
      end
    else
      throw({:error, l("The fediverse instances directory is disabled on this instance")})
    end
  end

  def handle_event("load_more", attrs, socket) do
    %{instances: instances, instances_metadata: metadata, page_info: page_info} =
      list_instances(Bonfire.UI.Common.LiveHandlers.unwrap_namespaced_params(attrs, __MODULE__))

    {:noreply,
     socket
     |> assign(
       loaded: true,
       instances: e(assigns(socket), :instances, []) ++ instances,
       instances_metadata: Map.merge(e(assigns(socket), :instances_metadata, %{}), metadata),
       page_info: page_info
     )}
  end

  defp list_instances(attrs) do
    %{edges: instances, page_info: page_info} =
      maybe_apply(Instances, :list_paginated, [attrs],
        fallback_return: %{edges: [], page_info: nil}
      )

    peer_ids = Enum.map(instances, & &1.id)

    user_counts =
      maybe_apply(Instances, :count_users_by_peer_ids, [peer_ids], fallback_return: %{})

    last_activities =
      maybe_apply(Instances, :last_activity_by_peer_ids, [peer_ids], fallback_return: %{})

    instances_metadata =
      Map.new(instances, fn instance ->
        {instance.id,
         %{
           user_count: Map.get(user_counts, instance.id, 0),
           last_activity: Map.get(last_activities, instance.id),
           first_seen: Map.get(instance, :inserted_at)
         }}
      end)

    %{instances: instances, instances_metadata: instances_metadata, page_info: page_info}
  end
end
