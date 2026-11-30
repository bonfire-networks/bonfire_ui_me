defmodule Bonfire.UI.Me.InstancePQSignatureSettingsTest do
  @moduledoc """
  The level of the post-quantum (ML-DSA) key that local actors sign RFC 9421 HTTP signatures with, for servers that verify ML-DSA, is an instance setting an admin picks in the federation settings.
  """
  use Bonfire.UI.Me.ConnCase, async: false

  @moduletag :ui

  # OTP has ML-DSA only when the OpenSSL it was built against does (3.5 or later); the setting is shown only then. The tag only when it lacks it: `--exclude skip` excludes on the tag being there, whatever its value.
  if :mldsa44 not in :crypto.supports(:public_keys), do: @moduletag(:skip)

  @path "/settings/instance/configuration"

  setup do
    account = fake_account!()
    admin = fake_admin!(account)

    # an instance setting is mirrored into the global app env, which the sandbox doesn't roll back
    previous = Application.get_env(:activity_pub, :pq_signature_level)

    on_exit(fn ->
      if is_nil(previous),
        do: Application.delete_env(:activity_pub, :pq_signature_level),
        else: Application.put_env(:activity_pub, :pq_signature_level, previous)
    end)

    {:ok, conn: conn(user: admin, account: account)}
  end

  test "an admin picks the ML-DSA level, and keys are made at it from then on", %{conn: conn} do
    assert ActivityPub.Safety.Keys.mldsa_level() == "ml-dsa-44"

    conn
    |> visit(@path)
    |> wait_async()
    |> assert_has("#pq_signature_level option[selected]", text: "ML-DSA-44")
    |> within("#federation_privacy_settings", fn session ->
      select(session, "Post-quantum signature level", option: "ML-DSA-65", exact_option: false)
    end)

    assert ActivityPub.Safety.Keys.mldsa_level() == "ml-dsa-65"
  end
end
