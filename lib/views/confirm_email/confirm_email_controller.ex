defmodule Bonfire.UI.Me.ConfirmEmailController do
  use Bonfire.UI.Common.Web, :controller
  alias Bonfire.Me.Accounts
  alias Bonfire.UI.Me.ConfirmEmailLive
  alias Bonfire.UI.Me.EmailLink

  def index(conn, _), do: render_page(conn)

  # Opening the emailed link only checks the token and shows a Confirm page. Mail scanners open links, so using the token up here would leave nothing for the person.
  def show(conn, %{"id" => token} = params) do
    case Accounts.check_confirm_token(token) do
      :ok ->
        EmailLink.confirm_page(conn, "/signup/email/confirm/" <> URI.encode_www_form(token),
          title: l("Confirm your email address"),
          intro: l("Press the button to finish creating your account."),
          button: l("Confirm my email")
        )

      {:error, :already_confirmed} ->
        already_confirmed(conn, params["redirect_uri"])

      {:error, :expired} ->
        show_error(conn, :expired)

      other ->
        error(other)
        show_error(conn, :not_found)
    end
  end

  # The Confirm page's button posts here: this uses the token up.
  def redeem(conn, %{"id" => token} = params) do
    redirect_uri = params["redirect_uri"]

    # Stash `go` (carried from the confirmation email) in the session as soon as we
    # consume the link, so the whole post-confirm chain — switch-user, then
    # create-profile, both ending in `redirect_to_previous_go` — recovers it.
    go = params["go"]
    conn = if is_binary(go) and go != "", do: set_go_after(conn, go), else: conn

    case Accounts.confirm_email(token) do
      {:ok, account} ->
        conn
        |> keep_invite_token(go)
        |> confirmed(account, redirect_uri)

      {:error, :already_confirmed, _} ->
        already_confirmed(conn, redirect_uri)

      {:error, :already_confirmed} ->
        already_confirmed(conn, redirect_uri)

      {:error, :expired, _} ->
        show_error(conn, :expired)

      {:error, :expired} ->
        show_error(conn, :expired)

      e ->
        error(e)
        show_error(conn, :not_found)
    end
  end

  def create(conn, params) do
    form = Map.get(params, "confirm_email_fields", %{})

    # every outcome that depends on whether an account exists answers the same, so nobody can tell who has one
    case Accounts.request_confirm_email(form_cs(form), confirm_action: :confirm_again) do
      {:ok, _, _} ->
        render_page(conn, %{"requested" => true})

      {:error, reason} when reason in [:already_confirmed, :not_found] ->
        render_page(conn, %{"requested" => true})

      {:error, changeset} ->
        if EmailLink.neutral_form_error?(changeset) do
          render_page(conn, %{"requested" => true})
        else
          conn
          |> assign(:form, changeset)
          |> render_page()
        end
    end
  end

  # The message travels in the LiveView session of this one response. Saving it in the browser's session would repeat it on every later visit.
  defp render_page(conn, session \\ %{}) do
    conn
    |> delete_session(:error)
    |> delete_session(:requested)
    |> live_render(ConfirmEmailLive, session: session)
  end

  defp form_cs(params), do: Accounts.changeset(:confirm_email, params)

  # only here, as an email is confirmed once: someone who signed up with an invite link to a group or event is let in once
  defp keep_invite_token(conn, go) when is_binary(go) and go != "" do
    {conn, go} = Bonfire.UI.Me.SignupController.keep_invite_token(conn, go)
    set_go_after(conn, go)
  end

  defp keep_invite_token(conn, _go), do: conn

  defp confirmed(conn, %{id: id}, redirect_uri) do
    conn = put_session(conn, :current_account_id, id)

    conn
    # |> assign_flash(
    #   :info,
    #   l("Thanks for confirming your email address. Please create a user profile.")
    # )
    |> redirect_to(validate_redirect_uri(redirect_uri, path(:switch_user) || "/switch-user/"),
      type: :maybe_external
    )
  end

  defp already_confirmed(conn, redirect_uri) do
    conn
    |> assign_flash(
      :error,
      l("You've already confirmed your email address. You can log in now.")
    )
    |> redirect_to(validate_redirect_uri(redirect_uri, path(:login) || "/login/"),
      type: :maybe_external
    )
  end

  defp show_error(conn, text) do
    error(text)

    render_page(conn, %{"error" => text})
  end

  # Validate redirect_uri is safe for mobile app deep-linking
  # Only allows custom URL schemes (e.g., myapp://, com.example.app://)
  # Blocks web URLs and other schemes
  @blocked_schemes ~w(http https javascript data file mailto tel sms ftp)

  defp validate_redirect_uri(nil, default), do: default
  defp validate_redirect_uri("", default), do: default

  defp validate_redirect_uri(uri, default) when is_binary(uri) do
    case URI.parse(uri) do
      # Only allow custom schemes - these open the registered mobile app
      %URI{scheme: scheme} when is_binary(scheme) and scheme != "" ->
        if scheme in @blocked_schemes do
          default
        else
          uri
        end

      _ ->
        default
    end
  end

  defp validate_redirect_uri(_, default), do: default
end
