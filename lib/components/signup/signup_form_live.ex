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

  @doc "Whether they came with an invite link that can't be used (expired, used up, or not found)"
  prop dead_invite?, :boolean, default: false

  @doc "Where the form is sent, when it isn't on the signup page itself"
  prop action, :string, default: nil

  # the notice already has a button to the external sign-up page when it was given one, which leaves the contact address
  defp way_in(nil), do: Bonfire.UI.Me.InviteRequestLive.action()

  defp way_in(_external_signup_url) do
    email = Bonfire.UI.Me.InviteRequestLive.email()

    if email not in [nil, ""],
      do: {Bonfire.UI.Me.InviteRequestLive.href(email), l("Request an invite")}
  end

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
