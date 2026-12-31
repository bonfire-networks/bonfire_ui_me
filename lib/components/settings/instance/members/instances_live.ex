defmodule Bonfire.UI.Me.SettingsViewsLive.InstancesLive do
  use Bonfire.UI.Common.Web, :stateful_component

  Bonfire.Common.Settings.declare_settings_category(:federation_remote_instances,
    name: l("Known remote instances"),
    parent: :federation,
    link: "/settings/instance/remote_instances",
    scopes: [:instance],
    order: 4,
    access: [edit: {:any, [:mediate, :block]}]
  )

  alias Bonfire.Federate.ActivityPub.Instances

  Settings.declare_instance_tab(:remote_instances, access: [edit: {:any, [:mediate, :block]}])

  prop title, :string, default: nil

  # sent when an instance was (un)blocked: updates its row, keeping the other pages loaded so far
  def update(%{block_status_changed: id}, socket) do
    {:ok,
     update(socket, :instances, fn instances ->
       Enum.map(instances || [], fn
         %{id: ^id, display_hostname: host} = instance ->
           with_block_status(instance, instance_circles([host])[host])

         instance ->
           instance
       end)
     end)}
  end

  def update(assigns, socket) do
    socket = assign(socket, assigns)

    # Set page_title if title prop is provided
    if socket_connected?(socket) && e(assigns, :title, nil) do
      send_self(page_title: e(assigns, :title, nil))
    end

    {:ok,
     assign(
       socket,
       if(socket_connected?(socket),
         do: list_instances(),
         else: [instances: [], page_info: nil, instances_metadata: %{}]
       )
     )}
  end

  def handle_event("load_more", attrs, socket) do
    %{page_info: page_info, instances: instances, instances_metadata: metadata} =
      list_instances(attrs)

    {:noreply,
     socket
     |> assign(
       loaded: true,
       instances: e(assigns(socket), :instances, []) ++ instances,
       instances_metadata: Map.merge(e(assigns(socket), :instances_metadata, %{}), metadata),
       page_info: page_info
     )}
  end

  def list_instances(attrs \\ nil) do
    %{edges: instances, page_info: page_info} =
      maybe_apply(
        Instances,
        :list_paginated,
        [[skip_boundary_check: true, paginate: input_to_atoms(attrs)]],
        fallback_return: %{edges: [], page_info: nil}
      )

    peer_ids = Enum.map(instances, & &1.id)

    # Batch query for user counts (single query instead of N+1)
    user_counts =
      maybe_apply(Instances, :count_users_by_peer_ids, [peer_ids], fallback_return: %{})

    # Batch query for last activity timestamps
    last_activities =
      maybe_apply(Instances, :last_activity_by_peer_ids, [peer_ids], fallback_return: %{})

    # an instance is on block lists as its circle, not as its `Peer`
    circles = instance_circles(Enum.map(instances, & &1.display_hostname))

    # TODO: implement `Bonfire.Boundaries.Blocks.LiveHandler.update_many` so we don't do n+1 on these!
    # For now, keep the existing block status computation
    instances =
      Enum.map(instances, &with_block_status(&1, circles[&1.display_hostname]))
      |> debug("instances")

    # Build metadata map with counts and timestamps
    instances_metadata =
      Map.new(instances, fn instance ->
        {instance.id,
         %{
           user_count: Map.get(user_counts, instance.id, 0),
           last_activity: Map.get(last_activities, instance.id),
           first_seen: Map.get(instance, :inserted_at)
         }}
      end)

    %{
      instances: instances,
      instances_metadata: instances_metadata,
      page_info: page_info
    }
  end

  defp instance_circles(hosts),
    do: maybe_apply(Instances, :get_instance_circles, [hosts], fallback_return: %{})

  defp with_block_status(instance, circle) do
    listed_as = circle || instance

    Map.merge(instance, %{
      ghosted_instance_wide?:
        Bonfire.Boundaries.Blocks.is_blocked?(listed_as, :ghost, :instance_wide),
      silenced_instance_wide?:
        Bonfire.Boundaries.Blocks.is_blocked?(listed_as, :silence, :instance_wide)
    })
  end
end
