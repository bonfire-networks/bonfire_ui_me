defmodule Bonfire.Me.Profiles.LiveHandler do
  use Bonfire.UI.Common.Web, :live_handler
  # import Bonfire.Common.Text

  # TODO: use Profiles context instead?
  alias Bonfire.Me.Integration
  alias Bonfire.Me.Users

  def handle_event("validate", _params, socket) do
    {:noreply, socket}
  end

  def handle_event(
        "save",
        _data,
        %{assigns: %{trigger_submit: trigger_submit}} = socket
      )
      when trigger_submit == true do
    {
      :noreply,
      assign(socket, trigger_submit: false)
    }
  end

  def handle_event("save", params, socket) do
    # params = input_to_atoms(params)

    with {:ok, _edit_profile} <-
           Users.update(current_user_required!(socket), params,
             context: assigns(socket)[:__context__] || current_account_or_id(socket)
           ) do
      # debug(icon: Map.get(params, "icon"))
      cond do
        # handle controller-based upload
        Text.strlen(Map.get(params, "icon")) > 0 or
            Text.strlen(Map.get(params, "image")) > 0 ->
          {
            :noreply,
            assign(socket, trigger_submit: true)
            |> assign_flash(:info, "Details saved!")
            |> redirect_to("/user")
          }

        true ->
          {:noreply,
           socket
           |> assign_flash(:info, "Profile saved!")
           |> redirect_to("/user")}
      end
    end
  end

  def handle_event("delete_profile_image", %{"kind" => kind}, socket)
      when kind in ["icon", "banner"] do
    type = String.to_existing_atom(kind)
    user = current_user_required!(socket)

    with {:ok, updated_user} <- Bonfire.Me.Profiles.unset_profile_image(type, user) do
      # Users.update doesn't refresh assocs after nil-ing the FK, so clear the in-memory struct too
      {updated_user, flash} =
        case type do
          :icon ->
            {deep_merge(updated_user, %{profile: %{icon: nil, icon_id: nil}}),
             l("Avatar removed!")}

          :banner ->
            {deep_merge(updated_user, %{profile: %{image: nil, image_id: nil}}),
             l("Background image removed!")}
        end

      if type == :icon do
        Bonfire.UI.Common.PersistentLive.maybe_send(
          assigns(socket)[:__context__],
          %{__context__: %{current_user: updated_user}}
        )
      end

      {:noreply,
       socket
       |> assign_flash(:info, flash)
       |> send_self_global(current_user: updated_user)
       # TODO: assign the updated profile instead of reloading the page
       |> redirect_to(current_url(socket), reload: true)}
    end
  end

  def set_profile_image(:icon, %{} = user, uploaded_media, assign_field, socket) do
    with {:ok, user} <-
           Bonfire.Me.Profiles.set_profile_image(:icon, user, uploaded_media) do
      updated_user = deep_merge(user, %{profile: %{icon: uploaded_media}})

      # Send updated user to PersistentLive so composer gets updated avatar
      Bonfire.UI.Common.PersistentLive.maybe_send(
        assigns(socket)[:__context__],
        %{__context__: %{current_user: updated_user}}
      )

      {:noreply,
       socket
       |> assign_flash(:info, l("Avatar changed!"))
       |> assign(src: Bonfire.Files.IconUploader.remote_url(uploaded_media))
       |> send_self_global({assign_field, updated_user})}
    end
  end

  def set_profile_image(:banner, %{} = user, uploaded_media, assign_field, socket) do
    debug(assign_field)

    with {:ok, user} <-
           Bonfire.Me.Profiles.set_profile_image(:banner, user, uploaded_media) do
      {:noreply,
       socket
       |> assign_flash(:info, l("Background image changed!"))
       |> assign(src: Bonfire.Files.BannerUploader.remote_url(uploaded_media))
       |> send_self_global({assign_field, deep_merge(user, %{profile: %{image: uploaded_media}})})}
    end
  end

  def init(username_or_id, params, socket) do
    # debug(params)

    current_user = current_user(socket)
    current_user_id = id(current_user)
    current_username = e(current_user, :character, :username, nil)

    user =
      (params[:user] ||
         case username_or_id do
           nil ->
             #  current_user
             throw("No user to show")

           username when username == current_username ->
             current_user

           "@" <> username ->
             get(username)

           username ->
             get(username)
         end)
      |> repo().maybe_preload([:settings, character: :peered], prune: true)
      |> maybe_preload_shared_user()

    # |> repo().maybe_preload([:shared_user]) also ran on a group's profile (a `Category`, which has no `shared_user`), and raised

    # debug(user)

    user_id = id(user)
    username = e(user, :character, :username, nil) || username_or_id
    is_local? = Integration.is_local?(user)

    # show remote users only to logged in users
    if user_id &&
         (current_user_id || is_local? ||
            user_id ==
              maybe_apply(Bonfire.Federate.ActivityPub.AdapterUtils, :service_character_id, [])) do
      # debug(
      #   Bonfire.Boundaries.Controlleds.list_on_object(user),
      #   "boundaries on user profile"
      # )

      follows_me =
        current_user_id && current_user_id != user_id &&
          module_enabled?(Bonfire.Social.Graph.Follows, current_user) &&
          Utils.maybe_apply(
            Bonfire.Social.Graph.Follows,
            :follow_status,
            [user, current_user]
          )

      # situation = Bonfire.Boundaries.Blocks.LiveHandler.preload([%{__context__: assigns(socket).__context__, id: id(user), object_id: id(user), object: user, current_user: current_user}], caller_module: __MODULE__)
      # IO.inspect(situation, label: "situation2")
      # smart_input_prompt = if current_username == e(user, :character, :username, ""), do: l( "Write something..."), else: l("Write something for ") <> e(user, :profile, :name, l("this person"))
      # smart_input_prompt = nil

      # smart_input_text =
      #   if current_username == e(user, :character, :username, ""),
      #     do: "",
      #     else: "@" <> e(user, :character, :username, "") <> " "

      # preload(user, socket)
      socket
      |> assign(user_assigns(user, current_user, follows_me))
      |> maybe_assign_aliases(user)
      |> assign(Bonfire.Boundaries.Blocks.LiveHandler.preload_one(user, current_user))
      |> assign_new(:selected_tab, fn -> :timeline end)
      |> assign(
        character_type: :user,
        no_mobile_header: true,
        is_local?: is_local?
      )
      |> Bonfire.UI.Common.SEO.maybe_assign_seo(user)

      # |> assign_global(
      # following: following || [],
      # search_placeholder: search_placeholder,
      # smart_input_opts: %{prompt: smart_input_prompt, text_suggestion: smart_input_text}

      # to_circles: [{e(user, :profile, :name, e(user, :character, :username, l "someone")), uid(user)}]
      # )
    else
      if user do
        # redir to login and then come back to this page
        # redir to remote profile
        if Map.get(params, "remote_interaction") do
          path = path(user)

          socket
          |> set_go_after(path)
          |> assign_flash(
            :info,
            l("Please login first, and then... ") <>
              " " <> e(assigns(socket), :flash, :info, "")
          )
          |> redirect_to(path(:login) <> go_query(path))
        else
          redirect_to(
            socket,
            canonical_url(user),
            type: :maybe_external,
            fallback: "/error"
          )
        end
      else
        #  remote actor
        with true <- String.trim(username, "@") |> String.contains?("@"),
             {:ok, user} <-
               Utils.maybe_apply(
                 Bonfire.Federate.ActivityPub.AdapterUtils,
                 :get_or_fetch_and_create_by_username,
                 [username]
               ) do
          init(e(user, :character, :username, nil), params |> Map.put(:user, user), socket)
        else
          _ ->
            socket
            |> assign_flash(:error, l("Profile not found"))
            |> redirect_to(path(:error, :not_found))
        end
      end
    end
  end

  def get(username) do
    username =
      String.trim_trailing(
        username,
        "@" <> Bonfire.Common.URIs.base_domain()
      )

    with {:ok, user} <- Bonfire.Me.Users.by_username(username, preload: :profile) do
      user
    else
      _ ->
        # handle other character types beyond User
        with {:ok, character} <- Bonfire.Common.Needles.get(username) do
          character
        else
          _ ->
            nil
        end
    end
  end

  def default_assigns(_is_guest?) do
    [
      is_guest?: false,
      without_sidebar: false,
      without_secondary_widgets: false,
      no_header: true,
      hide_tabs: false,
      smart_input: true,
      feed: nil,
      aliases: nil,
      page_info: [],
      page: "profile",
      showing_within: :profile,
      page_title: l("Profile"),
      feed_title: l("User timeline"),
      back: true,
      user: %{},
      canonical_url: nil,
      character_type: nil,
      path: "@",
      interaction_type: "follow",
      follows_me: false,
      no_index: false,
      boundary_preset: nil,
      silenced_instance_wide?: nil,
      ghosted_instance_wide?: nil,
      ghosted?: nil,
      silenced?: nil,
      selected_tab: :timeline,
      post_count: nil,
      followers_count: nil,
      following_count: nil,
      familiar_followers: []
    ]
  end

  def user_assigns(user, current_user, follows_me \\ false) do
    name = e(user, :profile, :name, l("Someone"))

    # viewing_username = e(user, :character, :username, "")

    title =
      if id(current_user) == id(user),
        do: l("Your profile"),
        else: name

    # weather_widget_enabled =
    #   Settings.get([Bonfire.Geolocate, :weather], nil, current_user: current_user)

    recent_publication_widget_enabled =
      Settings.get([Bonfire.OpenScience, :recent_publication_widget], false,
        current_user: current_user
      )

    # most_cited_publication_widget_enabled =
    #   Settings.get([Bonfire.OpenScience, :most_cited_publication_widget], false,
    #     current_user: current_user
    #   )

    author_topics_widget_enabled =
      Settings.get([Bonfire.OpenScience, :author_topics_widget], false,
        current_user: current_user
      )

    publication_types_widget_enabled =
      Settings.get([Bonfire.OpenScience, :publication_types_widget], false,
        current_user: current_user
      )

    pandora_public_lists_widget_enabled =
      module_enabled?(Bonfire.PanDoRa.Web.WidgetPublicListsLive, current_user)

    # ^ TODO: only use module_enabled

    sidebar_widgets = [
      guests: [
        secondary: [
          recent_publication_widget_enabled &&
            {Bonfire.OpenScience.RecentPublicationLive,
             [type: Surface.LiveComponent, id: "osn-recent-publication", user: user]},
          # most_cited_publication_widget_enabled &&
          #   {Bonfire.OpenScience.MostCitedPublicationLive, [id: "osn-most-cited-publication", user: user]},
          author_topics_widget_enabled &&
            {Bonfire.OpenScience.AuthorTopicsLive,
             [type: Surface.LiveComponent, id: "osn-author-topics", user: user]},
          publication_types_widget_enabled &&
            {Bonfire.OpenScience.PublicationTypesLive,
             [type: Surface.LiveComponent, id: "osn-publication-types", user: user]}
          # {Bonfire.Tag.Web.WidgetTagsLive, []},
          # {Bonfire.UI.Me.WidgetModsLive, []}
        ]
      ],
      users: [
        secondary: [
          pandora_public_lists_widget_enabled &&
            {Bonfire.PanDoRa.Web.WidgetPublicListsLive,
             [type: Surface.LiveComponent, id: "pandora-user-public-lists", user: user]},
          recent_publication_widget_enabled &&
            {Bonfire.OpenScience.RecentPublicationLive,
             [type: Surface.LiveComponent, id: "osn-recent-publication", user: user]},
          # most_cited_publication_widget_enabled &&
          #   {Bonfire.OpenScience.MostCitedPublicationLive,
          #    [type: Surface.LiveComponent, id: "osn-most-cited-publication", user: user]},
          author_topics_widget_enabled &&
            {Bonfire.OpenScience.AuthorTopicsLive,
             [type: Surface.LiveComponent, id: "osn-author-topics", user: user]},
          publication_types_widget_enabled &&
            {Bonfire.OpenScience.PublicationTypesLive,
             [type: Surface.LiveComponent, id: "osn-publication-types", user: user]},
          # weather_widget_enabled &&
          #   {Bonfire.Geolocate.WidgetForecastLive, [location: Settings.get([Bonfire.Geolocate, :location], nil, current_user: user)]},
          {Bonfire.Tag.Web.WidgetTagsLive, []}
          # {Bonfire.UI.Social.WidgetTrendingLinksLive, []},
          # {Bonfire.UI.Me.WidgetModsLive, []}
        ]
      ]
    ]

    # Only load counts if the setting is enabled (avoids unnecessary DB queries)
    {followers_count, following_count, post_count} =
      if Bonfire.UI.Common.show_activity_counts?(nil, current_user: current_user) do
        # accepted follows both ways in one query, the same numbers the profile hover card shows
        {followers, following} =
          Utils.maybe_apply(
            Bonfire.Social.Graph.Follows,
            :follow_counts,
            [user],
            fallback_return: {nil, nil}
          )

        # Count posts by this user
        posts =
          Utils.maybe_apply(
            Bonfire.Posts,
            :count_for_user,
            [user],
            fallback_return: nil
          )

        {followers, following, posts}
      else
        {nil, nil, nil}
      end

    familiar_followers =
      if current_user && id(current_user) != id(user) do
        compute_familiar_followers(current_user, user, limit: 5)
      else
        []
      end

    [
      page_title: title,
      user: user,
      canonical_url: canonical_url(user, preload_if_needed: false),
      name: name,
      follows_me: follows_me,
      followers_count: followers_count,
      following_count: following_count,
      post_count: post_count,
      familiar_followers: familiar_followers,
      # the profile's feed shows the user's posts, so the page also stays out of search engines when the user has search indexing off, as a post's own page does
      no_index:
        Bonfire.Common.Settings.get([Bonfire.Me.Users, :undiscoverable], false,
          current_user: user
        ) ||
          !Bonfire.Common.Extend.module_enabled?(Bonfire.Search.Indexer, user),
      sidebar_widgets: sidebar_widgets
    ]
    |> debug()
  end

  def maybe_assign_aliases(socket, user) do
    socket
    |> update(
      :aliases,
      fn
        nil ->
          if(Types.uid(user),
            do:
              Utils.maybe_apply(
                Bonfire.Social.Graph.Aliases,
                :list_aliases,
                [user],
                fallback_return: []
              )
              |> debug("list_aliases")
              |> e(:edges, []),
            else: []
          )

        aliases ->
          aliases
      end
    )
  end

  defp compute_familiar_followers(viewer, target, opts) do
    limit = Keyword.get(opts, :limit, 5)

    my_following_ids =
      case Utils.maybe_apply(
             Bonfire.Social.Graph.Follows,
             :list_followed,
             [viewer, [paginate?: false, type: Bonfire.Data.Identity.User]],
             fallback_return: []
           ) do
        %{edges: edges} when is_list(edges) ->
          Enum.map(edges, &id(e(&1, :edge, :object, nil) || e(&1, :object, nil) || &1))
          |> Enum.reject(&is_nil/1)

        edges when is_list(edges) ->
          Enum.map(edges, &id(e(&1, :edge, :object, nil) || e(&1, :object, nil) || &1))
          |> Enum.reject(&is_nil/1)

        _ ->
          []
      end

    if my_following_ids == [] do
      []
    else
      familiar_ids =
        Bonfire.Social.Edges.batch_subjects_exist?(
          Bonfire.Data.Social.Follow,
          target,
          my_following_ids
        )

      if MapSet.size(familiar_ids) > 0 do
        familiar_ids
        |> MapSet.to_list()
        |> Enum.take(limit)
        |> Enum.flat_map(fn fid ->
          case Bonfire.Me.Users.by_id(fid, preload: :profile) do
            {:ok, user} -> [user]
            _ -> []
          end
        end)
      else
        []
      end
    end
  rescue
    _ -> []
  end

  def set_image_setting(:icon, scope, uploaded_media, settings_key, socket) do
    url = Bonfire.Files.permanent_url(nil, uploaded_media)
    # |> debug("icon url")

    with {:ok, settings} <-
           Bonfire.Common.Settings.put(
             settings_key,
             url,
             scope: scope,
             socket: socket
           ) do
      {
        :noreply,
        socket
        |> assign_flash(:info, l("Icon changed!"))
        |> assign(src: url)
        |> maybe_assign_context(settings)
        #  |> redirect_to(~p"/about")
      }
    else
      # refused by the key's declared type (eg. `:image`, `Bonfire.UI.Common.GuestBoardLive.banner_image/0`)
      {:error, message} when is_binary(message) ->
        {:noreply, assign_flash(socket, :error, message)}

      other ->
        other
    end
  end

  def set_image_setting(:banner, scope, uploaded_media, settings_key, socket) do
    url = Bonfire.Files.BannerUploader.permanent_url(uploaded_media)

    with {:ok, settings} <-
           Bonfire.Common.Settings.put(
             settings_key,
             url,
             scope: scope,
             socket: socket
           ) do
      {
        :noreply,
        socket
        |> assign_flash(:info, l("Image changed!"))
        |> assign(src: url)
        |> maybe_assign_context(settings)
        #  |> redirect_to(~p"/about")
      }
    else
      # refused by the key's declared type (eg. `:image`, `Bonfire.UI.Common.GuestBoardLive.banner_image/0`)
      {:error, message} when is_binary(message) ->
        {:noreply, assign_flash(socket, :error, message)}

      other ->
        other
    end
  end

  # only a user can be shared between accounts; other profiles (eg. a group's, when its own pages are off) have no `shared_user`
  defp maybe_preload_shared_user(%Bonfire.Data.Identity.User{} = user),
    do: repo().maybe_preload(user, [:shared_user], prune: true)

  defp maybe_preload_shared_user(other), do: other
end
