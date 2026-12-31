defmodule Bonfire.UI.Me.RemoteInteractionLive do
  use Bonfire.UI.Common.Web, :surface_live_view

  on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]}

  def mount(params, session, socket) do
    # debug(session, "session")
    page =
      Text.text_only(
        e(params, "page", "Remote interaction") || e(session, "page", "Remote interaction")
      )

    by_id = e(params, "id", nil)

    url =
      case {e(params, "media_uri", nil), by_id} do
        # from the comments embed of a page with no thread yet: start it, as signing in would
        {media_uri, _} when is_binary(media_uri) -> page_post_ap_id(media_uri, params, socket)
        # from a link built without the object (the comments embed, a restricted page, a button clicked while signed out): look it up now, the first place it's needed
        {_, id} when is_binary(id) -> ap_id_by_id(id)
        _ -> nil
      end ||
        if(is_nil(by_id), do: Text.text_only(e(params, "url", nil) || e(session, "url", nil)))

    go = e(params, "go", nil) || e(params, "go", nil)

    params = Map.put(params, "go", Text.text_only(go || url))

    {:ok,
     socket
     |> assign(:canonical_url, url)
     |> assign_global(:go, go)
     |> assign(:name, Text.text_only(e(params, "name", nil) || e(session, "name", nil)))
     |> assign(
       :interaction_type,
       # a slug, not a localised verb: it arrives in a query param, so localising it upstream made
       # the URL differ per locale and rendered whatever text happened to arrive
       interaction_type(e(params, "type", nil) || e(session, "type", nil))
     )
     |> assign(
       :federating?,
       # an id that gave no address names something another server couldn't reach, so an account there could do nothing with it
       # nil when federation is set to manual
       module_enabled?(Bonfire.Federate.ActivityPub) and
         Bonfire.Federate.ActivityPub.federating?() == true and
         (is_nil(by_id) or is_binary(url))
     )
     |> Bonfire.UI.Me.LoginLive.assign_defaults(params, session)
     |> Bonfire.UI.Me.SignupLive.assign_defaults(params, session, form_key: :signup_form)
     # the sign-in and sign-up tabs' defaults set their own page and title, and the page is this one
     |> assign(:page, page)
     |> assign(:page_title, page)}
  end

  # the AP id of the page's Media post, created when missing under the embed's rules (an import author, else the signed-in user); the embed can link here from a page rendered before an import author was configured
  defp page_post_ap_id(media_uri, params, socket) do
    creator =
      maybe_apply(Bonfire.UI.Social.EmbedThreads, :creator, [current_user(socket)],
        fallback_return: nil
      )

    with {:ok, media} <-
           maybe_apply(
             Bonfire.UI.Social.EmbedThreads,
             :get_or_create,
             # a guest's GET can start a thread, so each IP gets a few attempts a minute (the one shared bucket when the address is not known)
             [
               media_uri,
               params,
               creator,
               [rate_limit_ip: e(assigns(socket), :user_ip, nil) || peer_ip(socket) || "unknown"]
             ],
             fallback_return: nil
           ),
         ap_id when is_binary(ap_id) <-
           Bonfire.Common.URIs.canonical_url(media) do
      ap_id
    else
      _ -> nil
    end
  end

  # the client's address, as the socket's connect info gives it (also on the first, static render): the one a trusted proxy forwards, else the connection's own (same rule as the `TrustedRemoteIp` plug)
  defp peer_ip(socket) do
    with connect_info when not is_nil(connect_info) <- socket.private[:connect_info],
         %{address: address} <- Phoenix.LiveView.get_connect_info(socket, :peer_data),
         client =
           Bonfire.UI.Common.Plugs.TrustedRemoteIp.client_ip(
             address,
             Phoenix.LiveView.get_connect_info(socket, :x_headers)
           ),
         ip when is_list(ip) <- :inet.ntoa(client) do
      to_string(ip)
    else
      _ -> nil
    end
  end

  # the address another server is to fetch, for what the id names, when it can reach it at all; loaded here with its locality, which `canonical_url` reads
  defp ap_id_by_id(id) do
    with id when is_binary(id) <- Types.uid(id),
         {:ok, object} <- Bonfire.Common.Needles.get(id, skip_boundary_check: true),
         object <-
           Bonfire.Common.Repo.maybe_preload(object, [:peered, character: [:peered]], prune: true),
         true <-
           maybe_apply(
             Bonfire.Federate.ActivityPub.AdapterUtils,
             :remotely_reachable?,
             [object],
             fallback_return: false
           ),
         ap_id when is_binary(ap_id) <- Bonfire.Common.URIs.canonical_url(object) do
      ap_id
    else
      _ -> nil
    end
  end

  # any slug naming a real verb is accepted, rather than a fixed list that would silently rewrite
  # a new interaction to "follow"; unresolvable input is not echoed back, since it arrives from a
  # query param
  defp interaction_type(type) when is_binary(type) do
    if Bonfire.Boundaries.Verbs.verb_name(Types.maybe_to_atom!(type)), do: type, else: "follow"
  end

  defp interaction_type(_), do: "follow"

  def generate_url(type, name, url, opts) do
    "/remote_interaction?type=#{type}&name=#{name}&url=#{url}&go=#{go(opts)}"
  end

  @doc "The same link for a caller that holds only the id of what to interact with: the page looks it up when opened (`mount/3`), rather than every page showing the link looking it up whether anyone clicks or not."
  def generate_url_by_id(type, name, id, opts) do
    "/remote_interaction?type=#{type}&name=#{name}&id=#{id}&go=#{go(opts)}"
  end

  defp go(opts) do
    assigns = assigns(opts)

    e(assigns, :go, nil) ||
      e(assigns, :__context__, :go, nil) ||
      e(assigns, :__context__, :current_params, "go", nil)
  end
end
