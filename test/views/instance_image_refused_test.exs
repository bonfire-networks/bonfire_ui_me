defmodule Bonfire.UI.Me.InstanceImageRefusedTest do
  @moduledoc """
  `Bonfire.Me.Profiles.LiveHandler.set_image_setting/5` for the instance's icon and banner (the site design Studio and the instance's Identity page): when the uploaded image's address is refused by the key's declared `:image` type, the page shows the refusal and stays up, and nothing is stored.
  """
  use Bonfire.UI.Me.ConnCase, async: false

  alias Bonfire.Common.Config
  alias Bonfire.Common.Settings

  @icon [:ui, :theme, :instance_icon]
  @banner [:ui, :theme, :instance_image]

  setup do
    # instance settings are mirrored into the global Application env, which the sandbox doesn't roll back: put back what was there
    originals = Map.new([@icon, @banner], &{&1, Config.get(&1)})
    on_exit(fn -> Enum.each(originals, fn {keys, value} -> Config.put(keys, value) end) end)

    account = fake_account!()
    admin = fake_admin!(account)

    socket = %Phoenix.LiveView.Socket{
      assigns: %{
        __changed__: %{},
        flash: %{},
        current_user: admin,
        current_account: account,
        __context__: %{current_user: admin, current_account: account}
      }
    }

    {:ok, socket: socket}
  end

  # an address with a space: `URIs.safe_link?/1` refuses it, as it would any address that isn't http(s) or a path here
  defp media, do: %Bonfire.Files.Media{path: "https://example.org/an image.png", metadata: %{}}

  test "a refused icon shows the refusal and stores nothing", %{socket: socket} do
    assert {:noreply, socket} =
             Bonfire.Me.Profiles.LiveHandler.set_image_setting(
               :icon,
               :instance,
               media(),
               @icon,
               socket
             )

    assert socket.assigns.flash["error"] =~ "must be the address of an image"
    refute Settings.get(@icon, nil, scope: :instance) == "https://example.org/an image.png"
  end

  test "a refused banner shows the refusal and stores nothing", %{socket: socket} do
    assert {:noreply, socket} =
             Bonfire.Me.Profiles.LiveHandler.set_image_setting(
               :banner,
               :instance,
               media(),
               @banner,
               socket
             )

    assert socket.assigns.flash["error"] =~ "must be the address of an image"
    refute Settings.get(@banner, nil, scope: :instance) == "https://example.org/an image.png"
  end
end
