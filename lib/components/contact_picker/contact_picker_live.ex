defmodule Bonfire.UI.Me.ContactPickerLive do
  @moduledoc """
  Picks people (and, optionally, one's own circles): the people one follows to begin with, then whoever a search finds. It keeps no choice of its own: the list picked is the `selected_recipients` prop, a list of `{id, name}` (or `{id, name, "circle"}` for a circle), and the parent holds it and changes it on the `toggle_event`.

  Used to pick who to send a new message to (the defaults, which belong to `Bonfire.UI.Messages`) and to pick who to invite to a group or event (`Bonfire.Invite.Links.Web.InvitePickerLive`). The events are the parent's: `toggle_event` (sent with `id`, `name` and `type`, to `toggle_target`) and `submit_event` (sent with the ids picked as `people` and `circles`, comma-separated, and `submit_values`).
  """
  use Bonfire.UI.Common.Web, :stateful_component

  prop selected_recipients, :list, default: []

  prop submit_label, :string, default: nil
  prop search_placeholder, :string, default: nil
  prop empty_search_text, :string, default: nil

  prop toggle_event, :string, default: "Bonfire.Messages:toggle_recipient"
  @doc "Where `toggle_event` goes: a component's `@myself`, or nil for the page's live view."
  prop toggle_target, :any, default: nil

  @doc "Sent by the button under the list, with `submit_label` as its text; none, no button (where the page's header or a form has its own)."
  prop submit_event, :string, default: nil

  @doc "More values sent with `submit_event`, as a map of name to value. No underscores in the names, as they are written as dashes in the attributes."
  prop submit_values, :map, default: %{}

  @doc "Shown above the button, such as an option of what it does."
  slot default

  @doc "The live handler that loads more of the suggested people on scroll (it gets `load_more` with context `contacts`, targeted at this component), or nil to load no more than the first page."
  prop load_more_handler, :string, default: "Bonfire.Messages"

  @doc "Whether the viewer's own circles are offered too (found by name in the search, and listed beside the suggested people)."
  prop show_circles, :boolean, default: false

  @doc "Colour of the check beside who is picked; `warning` for direct messages, which aren't encrypted."
  prop accent, :string, default: "primary", values: ["primary", "warning"]

  def mount(socket) do
    {:ok,
     socket
     |> assign(
       search_results: [],
       search_text: "",
       suggested_users: nil,
       circles: nil
     )}
  end

  def update(assigns, socket) do
    socket = assign(socket, assigns)

    socket =
      if is_nil(socket.assigns[:suggested_users]) do
        load_suggested_users(socket)
      else
        socket
      end

    {:ok, socket}
  end

  defp load_suggested_users(socket) do
    current_user = current_user(socket)

    suggested =
      if current_user do
        result =
          maybe_apply(Bonfire.Social.Graph.Follows, :list_my_followed, [
            current_user,
            [type: Bonfire.Data.Identity.User, limit: 20]
          ])

        edges =
          result
          |> e(:edges, result)
          |> List.wrap()
          |> Enum.map(&e(&1, :edge, :object, nil))
          |> Enum.reject(&is_nil/1)

        %{edges: edges, page_info: e(result, :page_info, nil)}
      else
        %{edges: [], page_info: nil}
      end

    assign(socket, suggested_users: suggested)
  end

  @doc "Returns {users, section_label, empty_message} based on current search state"
  def display_contacts(search_text, search_results, suggested_users) do
    if String.length(search_text || "") >= 2 do
      {search_results, l("Results"), l("No people found")}
    else
      {e(suggested_users, :edges, []), l("People you follow"),
       l("Search for people to start a conversation")}
    end
  end

  @doc "The circles to list: those of the viewer whose name matches the search (all of them when it is shorter than two letters), when circles are offered at all."
  def circles_for(_show_circles = true, current_user, search_text)
      when not is_nil(current_user) do
    needle = String.downcase(search_text || "")

    maybe_apply(Bonfire.Boundaries.Circles, :list_my_for_sidebar, [
      current_user,
      [exclude_stereotypes: true]
    ])
    |> List.wrap()
    |> Enum.filter(fn circle ->
      String.length(needle) < 2 or
        String.contains?(String.downcase(e(circle, :named, :name, "")), needle)
    end)
  end

  def circles_for(_, _, _), do: []

  @doc """
  Whether the person or circle is in the list picked.

      iex> Bonfire.UI.Me.ContactPickerLive.selected?([{"1", "Ada"}, {"2", "Friends", "circle"}], "2")
      true

      iex> Bonfire.UI.Me.ContactPickerLive.selected?([{"1", "Ada"}], "2")
      false
  """
  def selected?(selected, id), do: Enum.any?(selected, &(elem(&1, 0) == id))

  @doc "The kind of an entry of the list picked: `\"circle\"`, else `\"user\"`."
  def selected_type({_id, _name, "circle"}), do: "circle"
  def selected_type(_), do: "user"

  @doc "The ids of the entries of the list picked that are of the kind (`\"user\"` or `\"circle\"`), comma-separated."
  def selected_ids(selected, type),
    do:
      selected
      |> Enum.filter(&(selected_type(&1) == type))
      |> Enum.map_join(",", &elem(&1, 0))

  def handle_event("search_contacts", %{"search" => text}, socket) do
    text = String.trim(text)

    results =
      if String.length(text) >= 2 do
        Bonfire.Me.Users.search(text)
        |> Enum.map(fn
          %Needle.Pointer{activity: %{object: user}} -> user
          other -> other
        end)
      else
        []
      end

    {:noreply, assign(socket, search_results: results, search_text: text)}
  end
end
