defmodule Bonfire.UI.Me.InstanceSetupInviteLive do
  @moduledoc """
  The last page of setting up a new instance (`/settings/instance/setup/invite`), after `Bonfire.UI.Me.InstanceSetupPagesLive`: a first invite link, which is what the founder came for, and a test email, as whoever founds an instance never has to confirm their own address and so wouldn't notice that email is broken.

  How far the test email got and the invite made are in its address too (`current_path/1`), as a phone that goes to another app and back often reconnects, which mounts the page anew.

  Everything on it is optional. Its events are in `Bonfire.UI.Me.InstanceSetup.LiveHandler`.
  """
  use Bonfire.UI.Common.Web, :surface_live_view

  alias Bonfire.Common.DatesTimes

  on_mount {LivePlugs,
            [
              Bonfire.UI.Me.LivePlugs.LoadCurrentUser,
              Bonfire.UI.Me.LivePlugs.InstanceConfigureRequired
            ]}

  # four weeks: the link has a limit in days, and ends on the same weekday it was made
  @invite_days 28

  @path "/settings/instance/setup/invite"

  # what the address can say about the test email
  @kept %{"sent" => :sent, "arrived" => :arrived, "missing" => :missing}

  def mount(params, _session, socket) do
    {:ok,
     assign(socket,
       page_title: l("Invite people"),
       page: "instance_setup",
       without_sidebar: true,
       without_secondary_widgets: true,
       no_header: true,
       hide_mobile_dock: true,
       app_name: Bonfire.Mailer.app_name(),
       banner: Bonfire.UI.Common.GuestBoardLive.banner_image(),
       icon: Bonfire.Common.Config.get([:ui, :theme, :instance_icon]),
       email_address: Bonfire.Me.Accounts.email_address(current_account(socket)),
       sending_directly?: Bonfire.Mailer.sending_directly?(),
       sharing: sharing(),
       test_email: @kept[params["email"]],
       invite: made_invite(params["invite"], socket),
       # whether something was pressed since the page opened: only then may the focus move
       pressed?: false
     )}
  end

  def handle_async(name, result, socket),
    do: Bonfire.UI.Me.InstanceSetup.LiveHandler.handle_async(name, result, socket)

  @doc "The page's address, with how far it got."
  def current_path(assigns) do
    query =
      [email: assigns[:test_email], invite: id(assigns[:invite])]
      |> Enum.reject(fn {_, value} -> is_nil(value) end)
      |> URI.encode_query()

    if query == "", do: @path, else: @path <> "?" <> query
  end

  @doc "How many days the first invite link works for."
  def invite_days, do: @invite_days

  # what people need to join: an invite, or only the address. Invites can be needed but turned off, and then nobody can, unless the sign-up settings let some in (by email domain or sign-in service)
  defp sharing do
    cond do
      not Bonfire.Me.Accounts.instance_is_invite_only?() -> :address
      module_enabled?(Bonfire.Invite.Links) -> :invite
      Bonfire.Me.Accounts.signup_credentials_active?() -> :restricted
      true -> :closed
    end
  end

  # the id comes from the address, so only for someone who may make invites, and only one that still works
  defp made_invite(id, socket) when is_binary(id) do
    with true <- Bonfire.Boundaries.can?(assigns(socket)[:__context__], :invite, :instance),
         {:ok, invite} <- maybe_apply(Bonfire.Invite.Links, :get, [id], fallback_return: nil),
         true <- maybe_apply(Bonfire.Invite.Links, :redeemable?, [invite], fallback_return: false) do
      invite
    else
      _ -> nil
    end
  end

  defp made_invite(_, _), do: nil

  # to what takes the place of a pressed button, unless the person has moved on to another control meanwhile (sending can take a while)
  defp take_focus(false, _id), do: nil
  defp take_focus(true, id), do: js_take_focus("instance_setup_invite", "##{id}")

  defp email_heading(:sent), do: l("Did it arrive?")
  defp email_heading(:missing), do: l("Check your spam folder")
  defp email_heading(:failed), do: l("It couldn't be sent")
  defp email_heading(:arrived), do: l("Email works")
  defp email_heading(_), do: l("Check that email works")

  defp email_text(:sent, address), do: l("We sent an email to %{address}.", address: address)

  defp email_text(:missing, _),
    do: l("If it isn't there, ask whoever hosts this space to check its email settings.")

  defp email_text(:failed, _),
    do: l("Ask whoever hosts this space to check its email settings.")

  defp email_text(_, _),
    do: l("New people have to confirm their email address before they can join.")

  defp share_heading(:invite), do: l("Share an invite link")
  defp share_heading(:closed), do: l("Nobody can join yet")
  defp share_heading(_), do: l("Share your address")

  defp share_text(:invite), do: l("Send it to your group chat. Anyone who has it can join.")

  defp share_text(:address),
    do: l("Anyone can join from here, so there's no invite to make.")

  defp share_text(:restricted),
    do: l("Only the people your sign-up settings allow can join from here.")

  defp share_text(:closed),
    do:
      l(
        "People need an invite, and invites are turned off here. Turn them on in settings, or go back and let anyone join."
      )

  defp share_url(nil), do: Bonfire.Common.URIs.base_url()
  defp share_url(invite), do: url_path(:invite, id(invite))

  defp works_until(invite) do
    Bonfire.Invite.Links
    |> maybe_apply(:date_expires, [invite], fallback_return: nil)
    |> DatesTimes.format_date(format: :long)
  end
end
