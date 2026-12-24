defmodule Bonfire.UI.Me.DeleteDataTest do
  @moduledoc """
  "Delete some of my data" on the profile settings page: pick what to delete with the feed's filters, see how many items that is and the feed of them, then confirm after a sudo check. A queued job deletes them, and the profile stays.
  """
  use Bonfire.UI.Me.ConnCase, async: false
  use Oban.Testing, repo: Bonfire.Common.Repo

  @moduletag :ui
  @moduletag capture_log: true

  @events? Bonfire.Common.Extend.extension_enabled?(:bonfire_gatherings)
  @no_events "needs events, from `bonfire_gatherings`"

  import Bonfire.Posts.Fake

  alias Bonfire.Common.DatesTimes
  alias Bonfire.Gatherings.Events
  alias Bonfire.Posts
  alias Bonfire.Social.BulkDeleteWorker

  @path "/settings/user/delete_data"
  # the component, and the id of the filters editor inside it (which names its rows)
  @filters "#bulk-delete"
  @editor "#bulk-delete-filters"

  setup do
    account = fake_account!()
    me = fake_user!(account)

    # the test config pages feeds by 2, which would hide the third of my events in the preview
    Process.put([:bonfire, :default_pagination_limit], 10)

    {:ok, account: account, me: me}
  end

  defp session(account, me, extra \\ %{}) do
    conn(user: me, account: account)
    |> init_test_session(
      Map.merge(%{sudo_proof: %{password: System.system_time(:millisecond)}}, extra)
    )
  end

  defp create_event!(user, name) do
    assert {:ok, event} =
             Events.create(
               current_user: user,
               event_attrs: %{
                 post_content: %{name: name, summary: "Bring snacks"},
                 time_span: %{
                   has_beginning: ~U[2030-06-01 18:00:00.000000Z],
                   has_end: ~U[2030-06-01 23:00:00.000000Z]
                 }
               },
               boundary: "public"
             )

    event
  end

  defp create_post!(user, body, opts \\ %{}),
    do: fake_post!(user, "public", Map.merge(%{post_content: %{html_body: body}}, opts))

  defp old_post!(user, body, days),
    do: create_post!(user, body, %{id: DatesTimes.past(days, :day) |> DatesTimes.generate_ulid()})

  defp gone?(%{__struct__: Bonfire.Data.Social.Post} = post),
    do: match?({:error, _}, Posts.read(post.id, skip_boundary_check: true))

  defp gone?(event), do: match?({:error, _}, Events.read(event.id, skip_boundary_check: true))

  # what a person sees after choosing what to delete: the filters editor is on the page, Apply sends the choice to the component
  defp open(account, me) do
    session(account, me)
    |> visit(@path)
    |> wait_async()
  end

  defp apply_filters(session) do
    session
    |> click_button("#{@filters} [data-role=apply_filters]", "Apply filters")
    |> wait_async()
  end

  defp only(session, type) do
    session
    |> click_button("#{@filters} [data-toggle=#{type}] [data-id=only]", "Only")
  end

  defp setup_content(me) do
    events = for n <- 1..3, do: create_event!(me, "Garden party #{n}")
    posts = for n <- 1..2, do: create_post!(me, "Neighbourly post #{n}")
    {events, posts}
  end

  if !@events?, do: @tag(skip: @no_events)

  test "choosing Events counts and previews my 3 events, and none of my posts", %{
    account: account,
    me: me
  } do
    {_events, _posts} = setup_content(me)

    open(account, me)
    |> assert_has("#delete-data", text: "Delete some of my data")
    |> only("Event")
    |> apply_filters()
    |> assert_has("#bulk-delete", text: "3 items will be deleted")
    |> assert_has("#bulk-delete-preview", text: "Garden party 1")
    |> assert_has("#bulk-delete-preview", text: "Garden party 2")
    |> assert_has("#bulk-delete-preview", text: "Garden party 3")
    |> refute_has("#bulk-delete-preview", text: "Neighbourly post")
  end

  if !@events?, do: @tag(skip: @no_events)

  test "switching to Posts updates the count and the preview", %{account: account, me: me} do
    setup_content(me)

    open(account, me)
    |> only("Event")
    |> apply_filters()
    |> assert_has("#bulk-delete", text: "3 items will be deleted")
    # "Only" is a toggle: pressing it again lifts the Events choice, so Posts is the one left
    |> only("Event")
    |> only("post")
    |> apply_filters()
    |> assert_has("#bulk-delete", text: "2 items will be deleted")
    |> assert_has("#bulk-delete-preview", text: "Neighbourly post 1")
    |> assert_has("#bulk-delete-preview", text: "Neighbourly post 2")
    |> refute_has("#bulk-delete-preview", text: "Garden party")
  end

  test "choosing Older than 1 month selects only the old items", %{account: account, me: me} do
    old = old_post!(me, "Ancient musing", 40)
    recent = create_post!(me, "Fresh thought")

    open(account, me)
    |> click_button("#{@editor}_time_before_section button", "1 month")
    |> apply_filters()
    |> assert_has("#bulk-delete", text: "1 item will be deleted")
    |> assert_has("#bulk-delete-preview", text: "Ancient musing")
    |> refute_has("#bulk-delete-preview", text: "Fresh thought")

    # controls: both exist, so the count and the preview are what left the recent one out
    assert old.id != recent.id
  end

  if !@events?, do: @tag(skip: @no_events)

  test "the federate checkbox is on by default, and unticking it queues a job that does not federate",
       %{
         account: account,
         me: me
       } do
    create_event!(me, "Garden party")

    open(account, me)
    |> only("Event")
    |> apply_filters()
    |> assert_has("#bulk-delete input[name=federate][checked]")
    |> uncheck("Federate deletions")
    |> refute_has("#bulk-delete input[name=federate][checked]")
    |> click_link("Delete these items")
    |> click_button("Confirm")

    assert [job] = all_enqueued(worker: BulkDeleteWorker)
    assert job.args["federate"] == false
  end

  if !@events?, do: @tag(skip: @no_events)

  test "confirming after the sudo check queues the deletion, which removes my events and keeps my posts",
       %{account: account, me: me} do
    {events, posts} = setup_content(me)

    session =
      open(account, me)
      |> only("Event")
      |> apply_filters()
      |> assert_has("#bulk-delete", text: "3 items will be deleted")
      |> click_link("Delete these items")
      |> assert_has("#sudo-confirm-form")
      |> assert_has("p", text: "3 items will be deleted")
      |> assert_has("p", text: "Event")
      |> click_button("Confirm")
      |> assert_has("#sudo-done-go")

    assert [job] = all_enqueued(worker: BulkDeleteWorker)
    assert job.args["user_id"] == me.id
    assert job.args["federate"] == true
    refute Enum.any?(events, &gone?/1), "control: nothing is deleted before the job runs"

    assert %{success: 1} = Oban.drain_queue(queue: :deletion)

    assert Enum.all?(events, &gone?/1)
    refute Enum.any?(posts, &gone?/1)

    # the profile stays, and the done page links to where the job shows
    assert %{id: id} = Bonfire.Me.Users.get_current(me.id)
    assert id == me.id

    session
    |> click_link("Go back")
    |> assert_path("/settings/user/federation_status")
  end

  describe "placement" do
    test "the Your data nav lists Delete some of my data, Delete profile and Delete account", %{
      account: account,
      me: me
    } do
      open(account, me)
      |> assert_has("a[href='/settings/user/delete_data']", text: "Delete some of my data")
      |> assert_has("a[href='/settings/user/delete_profile']", text: "Delete profile")
      |> assert_has("a[href='/settings/account#account-delete']", text: "Delete account")
    end

    test "the Edit profile page no longer shows the two delete groups", %{
      account: account,
      me: me
    } do
      session(account, me)
      |> visit("/settings/user/profile")
      |> wait_async()
      |> refute_has("#delete-data")
      |> refute_has("#bulk-delete")
      |> refute_has("#profile-delete")
      |> refute_has("#verify-delete-profile")
    end

    test "Delete profile opens on its own page, and Delete account on the account page", %{
      account: account,
      me: me
    } do
      session(account, me)
      |> visit("/settings/user/delete_profile")
      |> wait_async()
      |> assert_has("#verify-delete-profile")
      |> refute_has("#bulk-delete")

      session(account, me)
      |> visit("/settings/account")
      |> wait_async()
      |> assert_has("#verify-delete-account")
    end
  end

  if !@events?, do: @tag(skip: @no_events)

  test "without a fresh sudo check, confirming asks me to verify first", %{
    account: account,
    me: me
  } do
    create_event!(me, "Garden party")

    conn(user: me, account: account)
    |> visit(@path)
    |> wait_async()
    |> only("Event")
    |> apply_filters()
    |> click_link("Delete these items")
    |> refute_has("#sudo-confirm-form")

    assert [] = all_enqueued(worker: BulkDeleteWorker)
  end
end
