defmodule Bonfire.UI.Me.DeleteDataSectionsTest do
  @moduledoc """
  The "Who could see it", "Keep posts that people interacted with" and "Keep posts in conversations with" rows of the filters editor are shown by "Delete some of my data" only, not by a feed's filters, and choosing a value changes the count and the preview.
  """
  use Bonfire.UI.Me.ConnCase, async: false

  @moduletag :ui
  @moduletag capture_log: true

  import Bonfire.Posts.Fake
  import Phoenix.LiveViewTest, only: [render_component: 2]

  @path "/settings/user/delete_data"
  @filters "#bulk-delete"
  @editor "#bulk-delete-filters"

  setup do
    account = fake_account!()
    me = fake_user!(account)
    other = fake_user!(account)

    Process.put([:bonfire, :default_pagination_limit], 10)

    {:ok, account: account, me: me, other: other}
  end

  defp open(account, me) do
    conn(user: me, account: account)
    |> visit(@path)
    |> wait_async()
  end

  defp apply_filters(session) do
    session
    |> click_button("#{@filters} [data-role=apply_filters]", "Apply filters")
    |> wait_async()
  end

  defp post!(user, boundary, body),
    do: fake_post!(user, boundary, %{post_content: %{html_body: body}})

  test "each row is on the delete page", %{account: account, me: me} do
    open(account, me)
    |> assert_has("#{@editor}_visibility_section", text: "Who could see it")
    |> assert_has("#{@editor}_exclude_interacted_section",
      text: "Keep posts that people interacted with"
    )
    |> assert_has("#{@editor}_exclude_threads_section", text: "Keep posts in conversations with")
  end

  test "keeping conversations with local people drops a post another local user replied to, and keeps a lone post of mine selected",
       %{account: account, me: me, other: other} do
    threaded = post!(me, "public", "Much discussed")
    post!(me, "public", "Said alone")

    fake_post!(other, "public", %{
      reply_to_id: threaded.id,
      post_content: %{html_body: "A reply from someone else"}
    })

    open(account, me)
    |> apply_filters()
    |> assert_has("#bulk-delete", text: "2 items will be deleted")
    |> click_button("#{@editor}_exclude_threads_section button", "Local")
    |> apply_filters()
    |> assert_has("#bulk-delete", text: "1 item will be deleted")
    |> assert_has("#bulk-delete-preview", text: "Said alone")
    |> refute_has("#bulk-delete-preview", text: "Much discussed")
  end

  test "the conversations row is shown when a host lists it, and sets the key" do
    attrs = %{id: "draft", feed_filters: %{}, context_key: :local, apply_to: :parent}

    assert render_component(
             Bonfire.UI.Social.FeedFiltersModalContentLive,
             Map.put(attrs, :sections, [:exclude_threads])
           ) =~
             "Keep posts in conversations with"

    {:ok, socket} =
      Bonfire.UI.Social.FeedFiltersModalContentLive.update(
        Map.put(attrs, :sections, [:exclude_threads]),
        %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}}}
      )

    {:noreply, chosen} =
      Bonfire.UI.Social.FeedFiltersModalContentLive.handle_event(
        "set_filter",
        %{"exclude_threads" => "remote"},
        socket
      )

    assert [:remote] == chosen.assigns.pending_filters.exclude_threads
  end

  test "no row is in a feed's filters, which list every row by default" do
    shown =
      render_component(Bonfire.UI.Social.FeedFiltersModalContentLive, %{
        id: "draft",
        feed_filters: %{},
        context_key: :local,
        apply_to: :parent
      })

    assert shown =~ "Origin", "control: the other rows are shown"
    refute shown =~ "Who could see it"
    refute shown =~ "Keep posts that people interacted with"
    refute shown =~ "Keep posts in conversations with"
  end

  test "choosing Public leaves only my public post, and choosing it again lifts it", %{
    account: account,
    me: me
  } do
    post!(me, "public", "Open to all")
    post!(me, "mentions", "Only for some")

    open(account, me)
    |> click_button("#{@editor}_visibility_section button", "Public")
    |> apply_filters()
    |> assert_has("#bulk-delete", text: "1 item will be deleted")
    |> assert_has("#bulk-delete-preview", text: "Open to all")
    |> refute_has("#bulk-delete-preview", text: "Only for some")
    |> click_button("#{@editor}_visibility_section button", "Public")
    |> apply_filters()
    |> assert_has("#bulk-delete", text: "2 items will be deleted")
  end

  test "choosing Other boundaries leaves only the post with them", %{account: account, me: me} do
    post!(me, "public", "Open to all")
    post!(me, "mentions", "Only for some")

    open(account, me)
    |> click_button("#{@editor}_visibility_section button", "Other boundaries")
    |> apply_filters()
    |> assert_has("#bulk-delete", text: "1 item will be deleted")
    |> assert_has("#bulk-delete-preview", text: "Only for some")
    |> refute_has("#bulk-delete-preview", text: "Open to all")
  end

  test "keeping what local people interacted with drops the liked post from the count and the preview",
       %{account: account, me: me, other: other} do
    liked = post!(me, "public", "Much liked")
    post!(me, "public", "Not noticed")
    assert {:ok, _} = Bonfire.Social.Likes.like(other, liked)

    open(account, me)
    |> apply_filters()
    |> assert_has("#bulk-delete", text: "2 items will be deleted")
    |> click_button("#{@editor}_exclude_interacted_section button", "Local")
    |> apply_filters()
    |> assert_has("#bulk-delete", text: "1 item will be deleted")
    |> assert_has("#bulk-delete-preview", text: "Not noticed")
    |> refute_has("#bulk-delete-preview", text: "Much liked")
  end
end
