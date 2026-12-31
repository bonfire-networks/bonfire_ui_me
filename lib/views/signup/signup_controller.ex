defmodule Bonfire.UI.Me.SignupController do
  use Bonfire.UI.Common.Web, :controller
  alias Bonfire.Me.Accounts
  alias Bonfire.UI.Me.SignupLive

  def index(conn, params) do
    secret =
      Plug.Conn.get_session(conn, :auth_second_factor_secret) ||
        Bonfire.Me.Accounts.SecondFactors.new()

    if invite = params["invite"] do
      # Store invite in session if provided in params
      Plug.Conn.put_session(conn, :invite, invite)
    else
      conn
    end
    |> Plug.Conn.put_session(:auth_second_factor_secret, secret)
    |> render_view(Map.put(params, "auth_second_factor_secret", secret))
  end

  def create(conn, form) do
    {account_attrs, form} = Map.pop(form, "account", %{})

    case attempt(conn, account_attrs, form) do
      {:ok, conn} ->
        conn

      {:error, :taken} ->
        # answers like a fresh signup, so the page doesn't tell whether the address has an account: its owner is emailed instead
        Accounts.notify_already_registered(e(account_attrs, "email", "email_address", nil))

        conn
        |> assign(:registered, :check_email)
        |> render_view(Map.put(form, "registered", :check_email))

      {:error, :email_confirmation_required} ->
        # also answers like a fresh signup: whoever really signed up gets their confirmation link again by email, anyone else learns nothing
        Accounts.resend_signup_confirmation(e(account_attrs, "email", "email_address", nil))

        conn
        |> assign(:registered, :check_email)
        |> render_view(Map.put(form, "registered", :check_email))

      {:error, :confirmation_email_failed} ->
        conn
        |> assign(:error, :confirmation_email_failed)
        |> render_view(form)

      {:error, changeset} ->
        conn
        |> assign(
          :error,
          EctoSparkles.Changesets.Errors.changeset_errors_string(
            changeset,
            false
          )
        )
        # FIXME?
        |> assign(:form, changeset)
        |> render_view(form)
    end
  end

  def attempt(conn, account_attrs, form \\ %{}, opts \\ []) do
    # debug(Plug.Conn.get_session(conn, :auth_second_factor_secret))
    # changeset = form_cs(conn, params)
    go = form["go"] || account_attrs["go"]
    invitation = invitation_after_signup(conn, account_attrs, form, go)
    form = if invitation != go, do: Map.put(form, "go", invitation), else: form

    case attempt_signup(conn, account_attrs, form, opts) do
      {:ok, %{email: %{confirmed_at: confirmed_at}} = account} when not is_nil(confirmed_at) ->
        {conn, form} =
          if invitation != go do
            {conn, invitation} = keep_invite_token(conn, invitation)
            # over any target saved earlier, which would win over the form's
            {set_go_after(conn, invitation), Map.put(form, "go", invitation)}
          else
            {conn, form}
          end

        {:ok,
         Bonfire.UI.Me.LoginController.logged_in(
           account,
           nil,
           conn,
           form,
           # signing up with a password means the user just typed it
           if(
             is_binary(
               e(account_attrs, "credential", "password", nil) ||
                 e(account_attrs, :credential, :password, nil)
             ),
             do: :password
           )
         )}

      {:ok, _account} ->
        {:ok,
         conn
         |> assign(:registered, :check_email)
         |> render_view(Map.put(form, "registered", :check_email))}

      other ->
        error(other)
    end
  end

  # signing up with an invite link to a group or event leads to it once they have a profile. It carries a token, so they only get it once they have signed up
  defp invitation_after_signup(conn, account_attrs, form, go) do
    email =
      e(account_attrs, "email", "email_address", nil) ||
        e(account_attrs, :email, :email_address, nil) ||
        e(account_attrs, :openid_email, nil) || e(account_attrs, "openid_email", nil)

    maybe_apply(
      Bonfire.Invite.Links,
      :go_after_signup,
      [invite(conn, account_attrs, form), email, go],
      fallback_return: go
    )
  end

  @doc "For someone whose email address was just confirmed (or needn't be) after signing up with an invite link to a group or event: keeps the token of the way back in their session, where it lets them in once. Returns `{conn, go}`, with any other `go` as given."
  def keep_invite_token(conn, go) do
    maybe_apply(Bonfire.Invite.Links.Web.SignedUpController, :keep_token, [conn, go],
      fallback_return: {conn, go}
    )
  end

  defp invite(conn, account_attrs, form),
    do: form["invite"] || account_attrs["invite"] || Plug.Conn.get_session(conn, :invite)

  def attempt_signup(conn, account_attrs, form \\ %{}, opts \\ []) do
    # the attributes hold the plaintext password, so only log which keys were sent
    debug(Map.keys(account_attrs), "Account attributes keys")

    Accounts.signup(
      account_attrs,
      opts
      |> Keyword.merge(
        invite: invite(conn, account_attrs, form),
        auth_second_factor_secret: Plug.Conn.get_session(conn, :auth_second_factor_secret),
        # the OAuth callback passes the provider directly when it signs someone up; the session only holds it for the no-email flow
        open_id_provider:
          opts[:open_id_provider] || Plug.Conn.get_session(conn, :open_id_provider),
        # so the confirmation email's link can send the user back where they came from
        go: form["go"] || account_attrs["go"]
      )
    )
    |> info("attempted signup")
  end

  def render_view(conn, session_params \\ %{}) do
    conn
    |> live_render(
      SignupLive,
      # the saved target (its own cookie, not the session), so the confirmation email's link carries it on, unless the form already has one
      session: Map.put_new(session_params, "go", go_after(conn))
    )
  end

  def form_cs(session) do
    # debug(session)
    Accounts.changeset(
      :signup,
      %{},
      invite: e(session, "invite", nil)

      # auth_second_factor_secret: e(session, "auth_second_factor_secret", nil)
    )

    # |> debug()
  end
end
