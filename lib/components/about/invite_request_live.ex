defmodule Bonfire.UI.Me.InviteRequestLive do
  @moduledoc "How a guest gets an account on an instance that has closed open sign-ups: its external sign-up page if there is one (such as a Ghost site), else its contact address for invite requests. The guest Sign up action reads it (`Bonfire.UI.Common.GuestAuthActionsLive`)."
  use Bonfire.Common.Utils

  @doc "The address set for invite requests, if any."
  def email,
    do:
      Config.declare_and_get(
        [
          category: :identity_auth,
          order: 4,
          name: l("Contact email for invite requests"),
          description:
            l(
              "Shown on the signup page when this instance is invite-only. Leave blank to hide the request-an-invite button."
            ),
          scopes: [:instance],
          type: :string
        ],
        [:ui, :theme, :instance_welcome, :invite_contact_email],
        nil
      )

  @doc "The mail link that writes to `email`."
  def href(email), do: "mailto:#{email}?subject=#{URI.encode(l("Invite request"))}"

  @doc "The action's `{link, label}`, or nil when the instance has set neither an external sign-up page nor a contact address."
  def action do
    cond do
      url = Bonfire.UI.Me.LoginLive.external_signup_url() -> {url, l("Sign up")}
      email() not in [nil, ""] -> {href(email()), l("Request an invite")}
      true -> nil
    end
  end
end
