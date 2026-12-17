defmodule Bonfire.UI.Me.SettingsViewsLive.SignupMethodsLive do
  @moduledoc """
  Which sign-in services may create accounts, and whether new members sign in with an email link: the row of the Registration & members page that edits both.

  One component for the two keys, as the second depends on the first: trusting a service (or limiting email domains) turns the email link on and locks it (`Bonfire.Me.Accounts.signup_credentials_active?/0`), which a generated toggle can't show.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  # the trusted services stay undeclared: each is saved under its own provider key, which only exists at runtime
  Bonfire.Common.Settings.declare_key([:bonfire_ui_me, :login, :passwordless_only],
    category: :registration,
    name: l("Passwordless signup (magic link)"),
    description:
      l(
        "New members sign in with an email link instead of a password (they can set a password later)."
      ),
    scopes: [:instance],
    # moderators see the configuration rows they can't change
    access: [read: :edit],
    type: :boolean,
    default: false,
    component: Bonfire.UI.Me.SettingsViewsLive.SignupMethodsLive
  )

  prop scope, :any, default: :instance
end
