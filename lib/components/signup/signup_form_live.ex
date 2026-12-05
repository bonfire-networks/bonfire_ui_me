defmodule Bonfire.UI.Me.SignupFormLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop form, :any
  prop error, :any
  prop invite, :any
  prop auth_second_factor_secret, :any, default: nil
  prop open_id_provider, :any, default: nil
  prop go, :any, default: nil
  prop external_signup_url, :string, default: nil
  prop gated_login_message, :string, default: nil

  defp prepare_error(e) when is_binary(e) do
    e
  end

  defp prepare_error({e, _}) when is_binary(e) do
    e
  end

  defp prepare_error({:error, e}) when is_binary(e) do
    e
  end

  defp prepare_error(e) when is_atom(e) do
    e
  end

  # TODO: shadowed by the `is_atom` clause above, as `nil` is an atom
  # defp prepare_error(nil) do
  #   nil
  # end

  defp prepare_error(e) do
    inspect(e)
  end
end
