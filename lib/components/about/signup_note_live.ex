defmodule Bonfire.UI.Me.SignupNoteLive do
  @moduledoc "How new accounts are made here: open to new members, or the rule of an instance that closed open sign-ups (an external sign-up page, allowed email domains or sign-in services, or invitation only)."
  use Bonfire.UI.Common.Web, :stateless_component

  alias Bonfire.Me.Accounts

  @doc "The note as `{:link, url, text}`, or `{:text, text}` when there is nowhere to send the visitor."
  def note do
    cond do
      not Accounts.instance_is_invite_only?() ->
        {:text, l("Open to new members")}

      url = Bonfire.UI.Me.LoginLive.external_signup_url() ->
        {:link, url, l("New accounts are created on %{site}", site: URI.parse(url).host || url)}

      Accounts.signup_credentials_active?() ->
        {:text, l("New accounts are limited to certain email domains or sign-in services")}

      true ->
        {:text, l("New accounts by invitation only")}
    end
  end
end
