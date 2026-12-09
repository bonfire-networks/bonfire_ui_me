defmodule Bonfire.UI.Me.ProfileBannerStoredTest do
  @moduledoc "A banner whose file is in S3 shows on its owner's profile hero, to the owner and to other local users, without needing an image library to make the upload."
  use Bonfire.UI.Me.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"
  @moduletag :ui

  alias Bonfire.Common.Config
  alias Bonfire.Files.Media

  setup do
    owner_account = fake_account!()
    owner = fake_user!(owner_account)
    banner = insert_s3_media!(owner)
    {:ok, owner} = Bonfire.Me.Profiles.set_profile_image(:banner, owner, banner)

    {:ok, owner: owner, owner_account: owner_account, banner: banner}
  end

  # a row as an upload to S3 leaves it: a locator in the S3 storage and no `path` (a presigned URL is never stored)
  defp insert_s3_media!(creator) do
    id = Needle.UID.generate()

    Config.repo().insert!(%Media{
      id: id,
      path: nil,
      size: 1234,
      media_type: "image/jpeg",
      creator_id: creator.id,
      metadata: %{"module" => to_string(Bonfire.Files.BannerUploader)},
      file: %Entrepot.Locator{
        id: "data/uploads/#{creator.id}/image/#{id}.jpg",
        storage: Entrepot.Storages.S3
      }
    })
  end

  test "the banner URL of the stored media is the redirect URL of its S3 file", %{banner: banner} do
    assert Bonfire.Common.Media.banner_url(banner, fallback: false) =~
             "/files/redir/s3/data/uploads/"
  end

  test "the banner URL of the user as loaded for the profile page is the redirect URL of its S3 file",
       %{owner: owner} do
    user = Bonfire.Me.Profiles.LiveHandler.get(owner.character.username)

    assert Bonfire.Common.Media.banner_url(user, fallback: false) =~
             "/files/redir/s3/data/uploads/"
  end

  test "I see my own banner", %{owner: owner, owner_account: owner_account, banner: banner} do
    conn(user: owner, account: owner_account)
    |> visit("/@#{owner.character.username}")
    |> wait_async()
    |> assert_has("[data-id=hero_background][style*='/files/redir/s3/'][style*='#{banner.id}']")
  end

  test "I see another local user's banner", %{owner: owner, banner: banner} do
    viewer_account = fake_account!()
    viewer = fake_user!(viewer_account)

    conn(user: viewer, account: viewer_account)
    |> visit("/@#{owner.character.username}")
    |> wait_async()
    |> assert_has("[data-id=hero_background][style*='/files/redir/s3/'][style*='#{banner.id}']")
  end
end
