defmodule Bonfire.UI.Me.PruneRemoteTest do
  @moduledoc """
  "Prune old remote content" in the instance settings: an instance admin sees how many old copies of other instances' posts would go and the feed of them, with what locals care about left out, then confirms after a sudo check. Others do not get the tab.
  """
  use Bonfire.UI.Me.ConnCase, async: false
  use Oban.Testing, repo: Bonfire.Common.Repo

  @moduletag :ui
  @moduletag :federation
  @moduletag capture_log: true

  import Bonfire.Posts.Fake
  import Tesla.Mock

  alias ActivityPub.Federator.Transformer
  alias Bonfire.Common.DatesTimes
  alias Bonfire.Federate.ActivityPub.Simulate
  alias Bonfire.Social.BulkDeleteWorker

  @path "/settings/instance/prune_remote"
  @filters "#bulk-delete"
  @editor "#bulk-delete-filters"

  @karen "https://mocked.local/users/karen"
  @kip "https://mocked.local/users/kip"
  @zed "https://other.local/users/dave"
  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    mock(fn
      %{method: :get, url: @karen} -> json(Simulate.actor_json(@karen))
      %{method: :get, url: @kip} -> json(Simulate.actor_json(@kip))
      %{method: :get, url: @zed} -> json(Simulate.actor_json(@zed))
      %{method: :get} -> %Tesla.Env{status: 404, body: ""}
    end)

    # a remote activity delivered to us is only dated up to a few days back, so old ones are asked to keep the date they claim
    previous = Application.get_env(:activity_pub, :published_within)
    Application.put_env(:activity_pub, :published_within, to_timeout(day: 1000))

    on_exit(fn ->
      if previous,
        do: Application.put_env(:activity_pub, :published_within, previous),
        else: Application.delete_env(:activity_pub, :published_within)
    end)

    account = fake_account!()
    admin = fake_admin!(account)
    local = fake_user!(account)

    Process.put([:bonfire, :default_pagination_limit], 10)

    {:ok, account: account, admin: admin, local: local}
  end

  defp session(account, user) do
    conn(user: user, account: account)
    |> init_test_session(%{sudo_proof: %{password: System.system_time(:millisecond)}})
  end

  defp open(account, user) do
    session(account, user)
    |> visit(@path)
    |> wait_async()
  end

  defp apply_filters(session) do
    session
    |> click_button("#{@filters} [data-role=apply_filters]", "Apply filters")
    |> wait_async()
  end

  defp published(days),
    do: DateTime.utc_now() |> DateTime.add(-days, :day) |> DateTime.to_iso8601()

  # ingests a public remote Note by `author`, `days` old, with `content` as its text
  defp remote_post(author, content, days) do
    post_id = "#{author}/statuses/prune-ui-#{System.unique_integer([:positive])}"
    published = published(days)

    activity = %{
      "type" => "Create",
      "id" => post_id <> "/activity",
      "actor" => author,
      "published" => published,
      "to" => [@public],
      "object" => %{
        "id" => post_id,
        "type" => "Note",
        "attributedTo" => author,
        "content" => content,
        "published" => published,
        "to" => [@public]
      }
    }

    assert {:ok, %{pointer: %{id: pointer_id}}} = Transformer.handle_incoming(activity)
    pointer_id
  end

  describe "the Prune remote content tab" do
    test "an admin sees the count and the preview of the old remote posts only, not what locals care about",
         %{account: account, admin: admin, local: local} do
      old = remote_post(@kip, "Ancient remote musing", 200)

      _recent = remote_post(@kip, "Fresh remote thought", 2)

      _local_old =
        fake_post!(local, "public", %{
          post_content: %{html_body: "Old local musing"},
          id: DatesTimes.past(60, :day) |> DatesTimes.generate_ulid()
        })

      liked = remote_post(@kip, "Liked remote musing", 200)
      assert {:ok, _} = Bonfire.Social.Likes.like(local, liked)

      _followed = remote_post(@karen, "Followed author musing", 200)
      {:ok, karen} = Simulate.fake_remote_user(@karen)
      assert {:ok, _} = Bonfire.Social.Graph.Follows.follow(local, karen)

      assert old

      open(account, admin)
      |> assert_has(@filters)
      |> apply_filters()
      |> assert_has("#{@filters} [data-role=bulk_delete_count]", text: "1 item will be deleted")
      |> assert_has("#bulk-delete-preview", text: "Ancient remote musing")
      |> refute_has("#bulk-delete-preview", text: "Fresh remote thought")
      |> refute_has("#bulk-delete-preview", text: "Old local musing")
      |> refute_has("#bulk-delete-preview", text: "Liked remote musing")
      |> refute_has("#bulk-delete-preview", text: "Followed author musing")
    end

    test "choosing an age in Older than changes the count and the preview", %{
      account: account,
      admin: admin
    } do
      _two_hundred = remote_post(@kip, "Two hundred days old musing", 200)
      _ancient = remote_post(@kip, "Ancient remote musing", 400)

      # control: the default age (6 months) selects both
      open(account, admin)
      |> apply_filters()
      |> assert_has("#{@filters} [data-role=bulk_delete_count]", text: "2 items will be deleted")
      |> assert_has("#bulk-delete-preview", text: "Two hundred days old musing")
      |> assert_has("#bulk-delete-preview", text: "Ancient remote musing")

      open(account, admin)
      |> click_button("#{@editor}_time_before_section button", "1 year")
      |> apply_filters()
      |> assert_has("#{@filters} [data-role=bulk_delete_count]", text: "1 item will be deleted")
      |> assert_has("#bulk-delete-preview", text: "Ancient remote musing")
      |> refute_has("#bulk-delete-preview", text: "Two hundred days old musing")
    end

    test "Older than opens on 6 months, the age in effect, and the count matches it", %{
      account: account,
      admin: admin
    } do
      _young = remote_post(@kip, "Hundred days old musing", 100)
      _old = remote_post(@kip, "Two hundred days old musing", 200)

      open(account, admin)
      |> assert_has("#{@editor}_time_before_section button.btn-primary", text: "6 months")
      |> refute_has("#{@editor}_time_before_section button.btn-primary", text: "Any time")
      |> apply_filters()
      |> assert_has("#{@filters} [data-role=bulk_delete_count]", text: "1 item will be deleted")
      |> assert_has("#bulk-delete-preview", text: "Two hundred days old musing")
      |> refute_has("#bulk-delete-preview", text: "Hundred days old musing")
    end

    test "picking an instance in Origin narrows the count and the preview, and Local is not offered",
         %{account: account, admin: admin} do
      remote_post(@kip, "Musing from the first instance", 200)
      remote_post(@zed, "Musing from the second instance", 200)

      # control: with no instance picked, both are selected
      open(account, admin)
      |> apply_filters()
      |> assert_has("#{@filters} [data-role=bulk_delete_count]", text: "2 items will be deleted")

      open(account, admin)
      |> assert_has("#{@editor}_origin_section button", text: "All other instances")
      |> refute_has("#{@editor}_origin_section button", text: "Anywhere")
      |> assert_has("#{@editor}_origin_section button", text: "Other instances")
      |> refute_has("#{@editor}_origin_section button", text: "This instance")
      |> click_button("#{@editor}_origin_section button", "Other instances")
      |> fill_in("Only these instances", with: "other.local")
      |> apply_filters()
      |> assert_has("#{@filters} [data-role=bulk_delete_count]", text: "1 item will be deleted")
      |> assert_has("#bulk-delete-preview", text: "Musing from the second instance")
      |> refute_has("#bulk-delete-preview", text: "Musing from the first instance")
    end

    test "the editor offers what selects an item and the four keep rules, each on its default", %{
      account: account,
      admin: admin
    } do
      remote_post(@kip, "Ancient remote musing", 200)

      open(account, admin)
      |> assert_has("#{@editor}_time_range_section")
      |> assert_has("#{@editor}_object_types_section")
      |> assert_has("#{@editor}_visibility_section", text: "Who could see it")
      |> assert_has("#{@editor}_visibility_section button.btn-primary", text: "Public")
      |> refute_has("#{@editor}_visibility_section button[disabled]", text: "Public")
      |> assert_has("#{@editor}_visibility_section button[disabled]", text: "Local instance only")
      |> assert_has("#{@editor}_visibility_section button[disabled]", text: "Other boundaries")
      |> assert_has("#{@editor}_visibility_section",
        text: "Only public posts can be pruned for now"
      )
      |> refute_has("#{@editor}_visibility_section button.btn-primary",
        text: "Local instance only"
      )
      |> refute_has("#{@editor}_visibility_section button.btn-primary", text: "Other boundaries")
      |> assert_has("#{@editor}_exclude_interacted_section",
        text: "Keep posts that people interacted with"
      )
      |> assert_has("#{@editor}_exclude_interacted_section button.btn-primary", text: "Local")
      |> assert_has("#{@editor}_exclude_threads_section",
        text: "Keep posts in conversations with"
      )
      |> assert_has("#{@editor}_exclude_threads_section button.btn-primary", text: "Local")
      |> assert_has("#{@editor}_exclude_followed_by_section",
        text: "Keep posts by people followed by"
      )
      |> assert_has("#{@editor}_exclude_followed_by_section button.btn-primary", text: "Local")
    end

    test "clicking a locked visibility choice changes neither the count nor the preview", %{
      account: account,
      admin: admin
    } do
      remote_post(@kip, "Plain remote musing", 200)

      session = open(account, admin)

      # a disabled button cannot be clicked, in the test client as in a browser
      for choice <- ["Local instance only", "Other boundaries"] do
        assert_raise ArgumentError, ~r/disabled/, fn ->
          click_button(session, "#{@editor}_visibility_section button", choice)
        end
      end

      session
      |> apply_filters()
      |> assert_has("#{@filters} [data-role=bulk_delete_count]", text: "1 item will be deleted")
      |> assert_has("#{@editor}_visibility_section button.btn-primary", text: "Public")
      |> refute_has("#{@editor}_visibility_section button.btn-primary", text: "Other boundaries")
      |> assert_has("#bulk-delete-preview", text: "Plain remote musing")
    end

    test "switching the interacted rule to Nobody adds the liked post to the count and the preview",
         %{account: account, admin: admin, local: local} do
      _plain = remote_post(@kip, "Plain remote musing", 200)
      liked = remote_post(@kip, "Liked remote musing", 201)
      assert {:ok, _} = Bonfire.Social.Likes.like(local, liked)

      # control: with the default rules the liked post is kept
      open(account, admin)
      |> apply_filters()
      |> assert_has("#{@filters} [data-role=bulk_delete_count]", text: "1 item will be deleted")
      |> assert_has("#bulk-delete-preview", text: "Plain remote musing")
      |> refute_has("#bulk-delete-preview", text: "Liked remote musing")

      open(account, admin)
      |> click_button("#{@editor}_exclude_interacted_section button", "Nobody")
      |> assert_has("#{@editor}_exclude_interacted_section button.btn-primary", text: "Nobody")
      |> refute_has("#{@editor}_exclude_interacted_section button.btn-primary", text: "Local")
      |> apply_filters()
      |> assert_has("#{@filters} [data-role=bulk_delete_count]", text: "2 items will be deleted")
      |> assert_has("#bulk-delete-preview", text: "Plain remote musing")
      |> assert_has("#bulk-delete-preview", text: "Liked remote musing")
    end

    test "confirming after the sudo check queues a remote prune that sends nothing to other servers",
         %{account: account, admin: admin} do
      remote_post(@kip, "Ancient remote musing", 200)
      outgoing = all_enqueued(queue: :federator_outgoing) |> Enum.map(& &1.id)

      open(account, admin)
      |> apply_filters()
      |> assert_has("#{@filters} [data-role=bulk_delete_count]", text: "1 item will be deleted")
      |> click_link("Delete these items")
      |> assert_has("#sudo-confirm-form")
      |> click_button("Confirm")
      |> assert_has("#sudo-done-go")

      assert [job] = all_enqueued(worker: BulkDeleteWorker)
      assert job.args["scope"] == "remote"
      assert job.args["user_id"] == admin.id
      assert (all_enqueued(queue: :federator_outgoing) |> Enum.map(& &1.id)) -- outgoing == []
    end

    test "a user who may not delete on the instance gets no tab, and no prune UI on a direct visit",
         %{account: account, admin: admin} do
      remote_post(@kip, "Ancient remote musing", 200)

      # the admin is an account-level role, so the other user has an account of their own
      other_account = fake_account!()
      other = fake_user!(other_account)

      # control: the admin's own account opens it
      open(account, admin) |> assert_has(@filters)

      session(other_account, other)
      |> visit(@path)
      |> refute_has(@filters)
      |> refute_has("#bulk-delete-preview")

      assert [] = all_enqueued(worker: BulkDeleteWorker)
    end
  end
end
