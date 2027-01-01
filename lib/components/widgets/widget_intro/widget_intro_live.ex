defmodule Bonfire.UI.Me.WidgetIntroLive do
  @moduledoc """
  The community's introduction (`AboutIntroLive`), then one line on who is here: the newest members' faces and names, how many others, and whether it takes new members. A widget on the guest homepage.

  Faces and names show only when the instance shows its people directory to guests (`Bonfire.UI.Common.GuestBoardLive.show_people?/1`); otherwise the line gives the count alone. The count shows only when the instance makes it public (`Bonfire.Me.Users.maybe_count/1`).
  """
  use Bonfire.UI.Common.Web, :stateless_component

  alias Bonfire.UI.Common.WidgetWelcomeLive
  alias Bonfire.UI.Me.WidgetHighlightUsersLive

  declare_widget(l("Introduction"),
    id: :intro,
    width: :wide,
    skeleton: :text,
    description: l("Your headline, welcome text and how to join")
  )

  # names written out, of the faces
  @names 2

  @doc "The newest local members guests may see (`Bonfire.UI.Me.WidgetHighlightUsersLive.list_users/1`) and the public member count (`Bonfire.UI.Common.WidgetWelcomeLive.community/1`, nil when hidden), each from its widget's cache. Pass `cache: :reset` to bust both, which returns `:ok`."
  def people(opts \\ []) do
    cache = Keyword.take(opts, [:cache])
    faces = WidgetHighlightUsersLive.list_users(cache)
    community = WidgetWelcomeLive.community(cache)

    # a reset returns `true` from each cache, not the data
    if opts[:cache] == :reset,
      do: :ok,
      else: %{faces: e(faces, :edges, []), count: e(community, :members, nil)}
  end

  @doc """
  What the line says about who is here, from the names shown and the member count (nil when the instance hides it).

      iex> Bonfire.UI.Me.WidgetIntroLive.here(["Mara", "Teodor"], 408)
      "Mara, Teodor and 406 others are here"

      iex> Bonfire.UI.Me.WidgetIntroLive.here(["Mara", "Teodor"], nil)
      "Mara, Teodor and others are here"

      iex> Bonfire.UI.Me.WidgetIntroLive.here(["Mara", "Teodor"], 2)
      "Mara and Teodor are here"

      iex> Bonfire.UI.Me.WidgetIntroLive.here(["Mara"], 1)
      "Mara is here"

      iex> Bonfire.UI.Me.WidgetIntroLive.here([], 408)
      "408 people"

      iex> Bonfire.UI.Me.WidgetIntroLive.here([], nil)
      nil
  """
  def here([], nil), do: nil
  def here([], count), do: lp("%{count} person", "%{count} people", count, count: count)

  def here(names, count) do
    joined = Enum.join(names, ", ")
    others = if count, do: count - length(names)

    cond do
      is_nil(count) ->
        l("%{names} and others are here", names: joined)

      others > 0 ->
        lp(
          "%{names} and %{count} other are here",
          "%{names} and %{count} others are here",
          others,
          names: joined,
          count: others
        )

      # everyone is named: at most `@names` (2) of them
      true ->
        case names do
          [name] -> l("%{name} is here", name: name)
          [a, b] -> l("%{a} and %{b} are here", a: a, b: b)
          _ -> l("%{names} are here", names: joined)
        end
    end
  end

  @doc "The first members' display names, written out in the line."
  def names(users) do
    users
    |> Enum.take(@names)
    |> Enum.map(&display_name/1)
    |> Enum.reject(&(&1 in [nil, ""]))
  end

  @doc "A member's name, else their username."
  def display_name(user), do: e(user, :profile, :name, nil) || e(user, :character, :username, nil)
end
