defmodule Bonfire.UI.Me.Test.ConnHelpers do
  use Bonfire.Common.Config

  # import ExUnit.Assertions
  # import Plug.Conn
  # import Phoenix.ConnTest

  # import Bonfire.UI.Common.Testing.Helpers

  # import Phoenix.LiveViewTest
  # # alias CommonsPub.Accounts
  # alias Bonfire.Data.Identity.Account
  # alias Bonfire.Data.Identity.User

  # @endpoint Application.compile_env!(:bonfire, :endpoint_module)

  @doc "The DOM id of a generated settings row, from the keys as written at the read site: the registry keeps them with the otp_app first (`Bonfire.Common.Config.keys_tree/1`)."
  def setting_row_id(keys),
    do:
      keys |> Bonfire.Common.Config.keys_tree() |> Bonfire.UI.Common.DeclaredSettingLive.dom_id()

  @doc "Saves a stand-in for the homepage visitors are served, in a folder of the test's own, as what clears the saved pages deletes files. Returns its path: the file is gone once they are cleared."
  def save_guest_homepage do
    dir = Path.join(System.tmp_dir!(), "guest_pages_#{System.unique_integer([:positive])}")
    ExUnit.Callbacks.on_exit(fn -> File.rm_rf(dir) end)
    Process.put([:bonfire_ui_common, Bonfire.UI.Common.StaticGenerator, :output_dir], dir)

    path = Path.join(dir, "index.html")
    File.mkdir_p!(dir)
    File.write!(path, "saved before the change")
    path
  end

  @doc "Puts the instance's settings at these keys back after the test: they are mirrored into the global Application env, which the sandbox doesn't roll back. For `async: false` tests."
  def restore_instance_settings_on_exit(keys_list) do
    originals = Enum.map(keys_list, &{&1, Config.get(&1)})
    ExUnit.Callbacks.on_exit(fn -> Enum.each(originals, &restore_setting/1) end)
  end

  defp restore_setting({keys, nil}) do
    # there may be nothing above the key to delete it from
    if Config.get(keys) != nil do
      [otp_app | keys] = Config.keys_tree(keys)
      Config.delete(keys, otp_app)
    end
  end

  defp restore_setting({keys, value}), do: Config.put(keys, value)
end
