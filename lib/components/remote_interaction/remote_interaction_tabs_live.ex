defmodule Bonfire.UI.Me.RemoteInteractionTabsLive do
  @moduledoc "The ways for a visitor to do something that needs an account: with one on another instance, by signing in, or by signing up. On the remote interaction page, and on any page that offers the same, which gets what the forms need from `forms/2`."
  use Bonfire.UI.Common.Web, :stateless_component

  alias Bonfire.UI.Me.LoginLive
  alias Bonfire.UI.Me.SignupLive

  @form_assigns [
    :form,
    :signup_form,
    :error,
    :invite,
    :passwordless_only?,
    :external_signup_url,
    :gated_login_message,
    :auth_second_factor_secret,
    :open_id_provider
  ]

  @doc "Whether to offer using an account on another instance"
  prop federating?, :boolean, default: false

  @doc "What to interact with, name and kind of interaction, as in `Bonfire.UI.Me.RemoteInteractionFormLive`"
  prop canonical_url, :string, default: nil
  prop name, :string, default: nil
  prop interaction_type, :string, default: "follow"
  prop form_action, :string, default: "/pub/remote_interaction"

  @doc "Where to go once signed in or up"
  prop go, :string, default: nil

  prop form, :any, default: nil
  prop signup_form, :any, default: nil
  prop error, :any, default: nil
  prop invite, :any, default: nil
  prop passwordless_only?, :boolean, default: false
  prop external_signup_url, :string, default: nil
  prop gated_login_message, :string, default: nil
  prop auth_second_factor_secret, :any, default: nil
  prop open_id_provider, :any, default: nil

  @doc "What the sign-in and sign-up forms need, for a page that isn't itself about signing in: only that, without the title and layout those pages set."
  def forms(params, session) do
    %{__changed__: nil, __context__: %{}}
    |> LoginLive.assign_defaults(params, session)
    |> SignupLive.assign_defaults(params, session, form_key: :signup_form)
    |> Map.take(@form_assigns)
  end
end
