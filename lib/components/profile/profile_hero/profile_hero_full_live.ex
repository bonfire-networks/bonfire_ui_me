defmodule Bonfire.UI.Me.ProfileHeroFullLive do
  use Bonfire.UI.Common.Web, :stateful_component
  # import Bonfire.UI.Me
  # import Bonfire.Common.Media

  alias Bonfire.Me.Profiles.LiveHandler

  prop user, :map
  # prop object, :map
  # prop object_id, :string, default: nil
  prop boundary_preset, :any, default: nil
  prop aliases, :any, default: nil

  prop skip_preload, :boolean, default: false
  prop ghosted?, :boolean, default: nil
  prop ghosted_instance_wide?, :boolean, default: nil
  prop silenced?, :boolean, default: nil
  prop silenced_instance_wide?, :boolean, default: nil

  prop character_type, :atom, default: nil
  prop is_local?, :boolean, default: false
  prop follows_me, :atom, default: false
  prop selected_tab, :any, default: nil
  prop block_status, :any, default: nil
  prop back, :any, default: nil
  prop back_type, :any, default: nil
  prop show_widgets_toggle, :boolean, default: false
  prop showing_within, :atom, default: :profile
  prop path, :string, default: "@"

  prop post_count, :any, default: nil
  prop followers_count, :any, default: nil
  prop following_count, :any, default: nil
  prop familiar_followers, :list, default: []

  @doc "The username under the name, without this instance's domain when it doesn't federate, since the domain is for finding them from other instances. Manual mode (`nil`) still federates."
  def shown_username(user) do
    federating? =
      maybe_apply(Bonfire.Federate.ActivityPub, :federating?, [], fallback_return: false) != false

    Bonfire.Me.Characters.display_username(user, federating?)
  end

  # NOTE: the update functions are not used in user profile page because it is currently used statelessles
  def update(%{skip_preload: true} = assigns, socket) do
    {:ok,
     socket
     |> assign(assigns)
     |> LiveHandler.maybe_assign_aliases(e(assigns, :user, nil) || e(assigns(socket), :user, nil))}
  end

  def update(assigns, %{assigns: %{skip_preload: true}} = socket) do
    {:ok,
     socket
     |> assign(assigns)
     |> LiveHandler.maybe_assign_aliases(e(assigns, :user, nil) || e(assigns(socket), :user, nil))}
  end

  def update(assigns, socket) do
    user = e(assigns, :user, nil) || e(assigns(socket), :user, nil)
    user_id = uid(user)

    socket =
      socket
      |> assign(assigns)
      |> LiveHandler.maybe_assign_aliases(user)

    # Only re-run block-status queries when the user prop changes — parent
    # re-renders (e.g. smart_input_opts changes) otherwise trigger an n+1.
    socket =
      if user_id && e(assigns(socket), :__preloaded_blocks_for, nil) == user_id do
        socket
      else
        socket
        |> assign(
          Bonfire.Boundaries.Blocks.LiveHandler.preload_one(
            user,
            current_user(socket)
          )
        )
        |> assign(:__preloaded_blocks_for, user_id)
      end

    {:ok, socket}
  end

  # def update_many([{%{skip_preload: true}, _}] = assigns_sockets) do
  #   assigns_sockets
  # end
  # def update_many(assigns_sockets) do
  #   Bonfire.Boundaries.Blocks.LiveHandler.update_many(assigns_sockets, caller_module: __MODULE__)
  # end
end
