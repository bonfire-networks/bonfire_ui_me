defmodule Bonfire.UI.Me.CharacterLive do
  use Bonfire.UI.Common.Web, :surface_live_view
  alias Bonfire.Me.Integration
  import Untangle

  # alias Bonfire.Me.Fake

  alias Bonfire.Me.Profiles.LiveHandler
  alias Bonfire.UI.Me.ProfileLive

  on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]}

  def mount(_params, _session, socket) do
    # info(params)
    {:ok,
     socket
     |> assign(LiveHandler.default_assigns(is_nil(current_user_id(socket))))
     |> assign_new(:selected_tab, fn -> :timeline end)}
  end

  def handle_params(params, url, socket) do
    current_user = current_user(socket)
    current_username = e(current_user, :character, :username, nil)

    {prefix, user_etc, username} =
      case maybe_sanitize_path(Map.get(params, "username")) || Map.get(params, "id") do
        nil ->
          {"@", current_user, current_username}

        username when username == current_username ->
          {"@", current_user, current_username}

        "@" <> username ->
          {"@", "/@" <> username, username}

        "+" <> username ->
          {"+", "/+" <> username, username}

        "&" <> username ->
          {"&", "/&" <> username, username}

        username ->
          # TODO: really need to query here?
          {nil, LiveHandler.get(username, current_user: current_user), username}
      end
      |> debug("user_etc")

    if user_etc do
      current_url = current_url(socket) || maybe_get(URI.parse(url), :path)

      if is_binary(user_etc) and current_url != user_etc do
        debug("redir to correct profile path")

        {:noreply,
         redirect_to(
           socket,
           user_etc
         )}
      else
        # with what `LiveHandler.user_assigns/2` reads, as `LiveHandler.init/3` loads for `ProfileLive`
        user_etc =
          if(is_binary(user_etc),
            do: LiveHandler.get(username, current_user: current_user),
            else: user_etc
          )
          |> repo().maybe_preload([:settings, character: :peered], prune: true)

        if not is_nil(id(current_user)) or Integration.is_local?(user_etc) or
             id(user_etc) in maybe_apply(
               Bonfire.Federate.ActivityPub.AdapterUtils,
               :service_character_ids,
               [],
               fallback_return: []
             ) do
          debug("show profile locally")

          maybe_redirect_to_path =
            case path(user_etc) |> maybe_sanitize_path() do
              "/discussion/" <> _ ->
                false

              "/character/" <> _ ->
                false

              "/&" <> username ->
                # workaround for groups bug
                module_enabled?(Bonfire.UI.Groups, current_user) && "/group/" <> username

              maybe_redirect_to_path ->
                maybe_redirect_to_path
            end
            |> debug(url)

          if is_binary(maybe_redirect_to_path) and current_url != maybe_redirect_to_path do
            {:noreply,
             redirect_to(
               socket,
               maybe_redirect_to_path
             )}
          else
            debug("show a simple fallback profile")

            socket
            |> assign_flash(
              :info,
              l(
                "The extension needed to display this doesn't seem installed or enabled. Showing a simplified profile instead..."
              )
            )
            |> debug("preassigned")
            |> assign(LiveHandler.user_assigns(user_etc, current_user) |> debug("user_assigns"))
            |> debug("assigned")
            |> debug("returned")
            |> assign(
              character_type: :unknown,
              path: prefix
            )
            |> prepare_feed_assigns(params, url, ..., user_etc)
          end
        else
          debug("redir to remote profile")

          {:noreply,
           redirect_to(
             socket,
             canonical_url(user_etc),
             type: :maybe_external
           )}
        end
      end
    else
      {:noreply,
       socket
       |> assign_flash(:error, l("Not Found"))
       |> redirect_to(path(:error, :not_found))}
    end
  end

  # a group or topic shows what is in its feed, as its own page does where there is one, rather than only what it did itself: a post put in our copy of a remote group's feed without the group announcing it (see `Bonfire.Social.Tags.put_in_mirror_feed/2`) is by its author. The feed is in `runtime_filters` because a `feed_id` isn't used to query when there is a `feed_name`. Without an outbox it falls back to what the group did itself, as an unscoped feed would list the whole instance. `:recent_discussions` is what a group's own page uses, and its RSS and Atom links are scoped to the group too
  defp prepare_feed_assigns(
         params,
         url,
         socket,
         %{__struct__: Bonfire.Classify.Category} = category
       ) do
    case Bonfire.Social.Feeds.feed_id(:outbox, category) do
      feed_id when is_binary(feed_id) ->
        {:noreply,
         assign(socket,
           selected_tab: :timeline,
           feed_name: :recent_discussions,
           feed_id: feed_id,
           # all time, as on a profile
           feed_filters: %{time_limit: 0},
           runtime_filters: %{feed_ids: [feed_id]},
           loading: false
         )}

      _ ->
        ProfileLive.prepare_feed_assigns(params, url, socket, category)
    end
  end

  defp prepare_feed_assigns(params, url, socket, user),
    do: ProfileLive.prepare_feed_assigns(params, url, socket, user)

  defp maybe_sanitize_path(path) when is_binary(path) do
    URI.decode(path)
  end

  defp maybe_sanitize_path(_), do: nil
end
