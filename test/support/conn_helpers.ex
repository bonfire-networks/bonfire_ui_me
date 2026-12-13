defmodule Bonfire.UI.Me.Test.ConnHelpers do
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
end
