defmodule Bonfire.UI.Me.InstanceSetup.LiveHandler do
  @moduledoc """
  The events of the three pages that set up a new instance: saves the first (`Bonfire.UI.Me.InstanceSetupLive`), switches what the second shows (`Bonfire.UI.Me.InstanceSetupPagesLive`), and sends the test email and makes the invite link of the last (`Bonfire.UI.Me.InstanceSetupInviteLive`).

  The first has its own `save` event rather than `Bonfire.Common.Settings:set`, which stays on the page after saving: the four choices go in one `Settings.set/2`, so a refused one saves none of them.
  """
  use Bonfire.UI.Common.Web, :live_handler

  alias Bonfire.Common.Config
  alias Bonfire.Common.Localise
  alias Bonfire.Common.Settings
  alias Bonfire.UI.Common.RateLimit
  alias Bonfire.UI.Me.InstanceSettingsLive
  alias Bonfire.UI.Me.InstanceSetupInviteLive
  alias Bonfire.UI.Me.InstanceSetupLive
  alias Bonfire.UI.Me.InstanceSetupPagesLive
  alias Bonfire.UI.Me.SiteStudioLive

  @doc "Whether to take this person to the setup page: the instance is a new one (`Bonfire.Me.Users` marks it when its first user is created), nobody has saved or skipped the page yet, and they can configure the instance."
  def offer?(socket) do
    Config.get([:ui, :instance_setup, :started]) == true and
      Config.get([:ui, :instance_setup, :done]) != true and
      Settings.can_configure_instance?(socket)
  end

  @doc """
  The `:handle_event` hook of the first two pages: runs what saves a choice as it is made (a colour, a widget), then clears the saved pages visitors are served. Continue and Skip do so too, but the page can also be left with Back or by closing it.

  An uploaded image is saved by its own component, see `Bonfire.UI.Me.InstanceSetupLookLive.set_image/5`.
  """
  def show_visitors(event, params, socket) do
    # the dashboard of members isn't a page visitors are served
    if SiteStudioLive.reloads_preview?(event) and assigns(socket)[:audience] != :members do
      case socket.view.handle_event(event, params, socket) do
        {:noreply, socket} ->
          InstanceSettingsLive.refresh_guest_pages(socket)
          {:halt, socket}

        # refused, so nothing was saved
        {:reply, reply, socket} ->
          {:halt, reply, socket}
      end
    else
      {:cont, socket}
    end
  end

  # saves nothing, only remembers what is filled in
  def handle_event("change", %{"setup" => %{} = choices}, socket),
    do: {:noreply, assign(socket, choices: choices)}

  # both leave the page, which would drop an image that is still on its way. Their buttons say to wait, but can be pressed, as can Enter in the form
  def handle_event(
        event,
        _params,
        %{assigns: %{banner_uploading?: banner?, icon_uploading?: icon?}} = socket
      )
      when event in ["save", "skip"] and (banner? or icon?),
      do: {:noreply, socket}

  def handle_event("save", %{"setup" => choices}, socket) do
    with {:ok, settings} <- to_settings(choices),
         {:ok, _} <- Settings.set(settings, socket: socket) do
      {:noreply, go_on(socket, "/settings/instance/setup/pages", l("Your choices are saved."))}
    else
      {:error, :name_missing} ->
        {:noreply, assign(socket, choices: choices, name_missing?: true)}

      other ->
        error(other, "Could not save the instance setup")

        {:noreply,
         socket
         |> assign(choices: choices, name_missing?: false)
         |> assign_error(l("Your choices could not be saved."))}
    end
  end

  def handle_event("skip", _params, socket) do
    case Settings.put([:ui, :instance_setup, :done], true, scope: :instance, socket: socket) do
      {:ok, _} ->
        # a colour or image may have been picked, which is saved already
        {:noreply, go_on(socket, "/")}

      # not sent on, as the dashboard would only bring them back here
      other ->
        error(other, "Could not remember that the instance setup was skipped")
        {:noreply, assign_error(socket, l("Setup could not be skipped."))}
    end
  end

  def handle_event("pages_done", _params, socket),
    do: {:noreply, go_on(socket, "/settings/instance/setup/invite")}

  # whose page `Bonfire.UI.Me.InstanceSetupPagesLive` shows
  def handle_event("pages_show", params, socket) do
    socket =
      InstanceSetupPagesLive.assign_audience(
        socket,
        InstanceSetupPagesLive.audience(params["for"])
      )

    {:noreply, keep_shown(socket)}
  end

  def handle_event("pages_preview", params, socket) do
    # reloads the list as well, so it doesn't come back with an old Undo
    socket =
      socket
      |> assign(preview?: params["on"] == "true")
      |> InstanceSetupPagesLive.assign_audience(assigns(socket).audience)

    {:noreply, keep_shown(socket)}
  end

  # its button isn't disabled while sending, as that would take the focus off it, so a second press gets here
  def handle_event("send_test_email", _params, %{assigns: %{test_email: :sending}} = socket),
    do: {:noreply, socket}

  # only ever to the sender's own address, so nothing about the recipient is read from the event
  def handle_event("send_test_email", _params, socket) do
    account = current_account(socket)

    with true <- Settings.can_configure_instance?(socket),
         address when is_binary(address) <- Bonfire.Me.Accounts.email_address(account),
         :ok <- RateLimit.check(:instance_setup_test_email, "account:#{id(account)}") do
      email = Bonfire.Me.Mails.test_email()

      # not waited for here: a mail server that can't be reached takes longer to give up than the browser waits for an event, after which it reloads the page
      {:noreply,
       socket
       |> assign(test_email: :sending)
       |> start_async(:send_test_email, fn -> send_within_limit(email, address) end)}
    else
      false ->
        {:noreply, assign_error(socket, l("Only instance admins can send a test email."))}

      {:error, seconds} when is_integer(seconds) ->
        {:noreply, assign_error(socket, l("Wait a minute before sending another test email."))}

      other ->
        error(other, "Could not send the test email")
        {:noreply, assign(socket, test_email: :failed)}
    end
  end

  def handle_event("test_email_arrived", %{"arrived" => "true"}, socket) do
    # for the dashboard's steps (`Bonfire.UI.Me.InstanceSetupStepsLive`): only the person can tell, so there is nothing to look up later
    remember(socket, :email_works)
    {:noreply, keep(socket, test_email: :arrived)}
  end

  def handle_event("test_email_arrived", _params, socket),
    do: {:noreply, keep(socket, test_email: :missing)}

  # sent along with the copying itself, which the browser does. For the dashboard's steps, like `email_works`
  def handle_event("address_copied", _params, socket) do
    remember(socket, :address_copied)
    {:noreply, socket}
  end

  # pressed twice before the link took the button's place: one is enough
  def handle_event("make_invite", _params, %{assigns: %{invite: %{}}} = socket),
    do: {:noreply, socket}

  # not `Bonfire.Invite.Links:generate`, which adds to the list of the Invites page. `create/2` checks who may invite
  def handle_event("make_invite", _params, socket) do
    case maybe_apply(
           Bonfire.Invite.Links,
           :create,
           [current_user_required!(socket), %{max_days_valid: InstanceSetupInviteLive.invite_days()}],
           fallback_return: {:error, :no_invites}
         ) do
      {:ok, invite} ->
        {:noreply, keep(socket, invite: invite)}

      other ->
        error(other, "Could not make the first invite")
        {:noreply, assign_error(socket, l("The invite link could not be made."))}
    end
  end

  @doc "The result of sending the test email, passed on by `Bonfire.UI.Me.InstanceSetupInviteLive`."
  def handle_async(:send_test_email, {:ok, {:ok, _}}, socket),
    do: {:noreply, keep(socket, test_email: :sent)}

  def handle_async(:send_test_email, other, socket) do
    error(other, "Could not send the test email")
    {:noreply, assign(socket, test_email: :failed)}
  end

  defp send_within_limit(email, address) do
    task = Task.async(fn -> Bonfire.Mailer.send_now(email, address) end)
    limit = Config.get([:ui, :instance_setup, :test_email_timeout], :timer.seconds(20))

    case Task.yield(task, limit) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      _ -> {:error, :timeout}
    end
  end

  # also in the address, so it is still there when a phone reconnects after a look at another app
  defp keep(socket, changes) do
    socket = assign(socket, [pressed?: true] ++ changes)
    patch_to(socket, InstanceSetupInviteLive.current_path(assigns(socket)), replace: true)
  end

  # as `keep/2`
  defp keep_shown(socket),
    do: patch_to(socket, InstanceSetupPagesLive.current_path(assigns(socket)), replace: true)

  # visitors may still be served saved pages from before. When those can't be cleared, its error is the message shown; else `message`, or none where nothing may have been picked
  defp go_on(socket, to, message \\ nil) do
    socket =
      case InstanceSettingsLive.publish_guest_pages(socket) do
        {:ok, _with_its_own_message} when is_nil(message) -> socket
        {:ok, socket} -> assign_flash(socket, :info, message)
        {:error, socket} -> socket
      end

    redirect_to(socket, to)
  end

  # a refusal is only logged, as what was pressed has worked
  defp remember(socket, key) do
    with {:error, error} <-
           Settings.put([:ui, :instance_setup, key], true, scope: :instance, socket: socket) do
      error(error, "Could not remember #{key} of the instance setup")
    end
  end

  # only the page's own choices, so nothing else sent with them is saved
  defp to_settings(%{"name" => name, "language" => language, "invite_only" => invite_only} = choices)
       when is_binary(name) and invite_only in ["true", "false"] do
    name = String.trim(name)
    # none is picked where the instance is on the on-demand mode, which the page doesn't offer: that mode is then left as it is
    federation = choices["federation"]

    cond do
      name == "" ->
        {:error, :name_missing}

      federation && federation not in Enum.map(InstanceSetupLive.federation_choices(), & &1.value) ->
        {:error, :unknown_federation_mode}

      # the setting declares these as its options, but `Settings.set/2` accepts any text for options worked out at runtime
      language not in Enum.map(Localise.locale_options(), &elem(&1, 0)) ->
        {:error, :unknown_language}

      true ->
        # the name and who can join belong to the same app, so they go under its one key: given apart, `Settings.set/2` keeps only one of them
        [app | _] = Config.keys_tree([:ui])

        {:ok,
         %{
           "scope" => "instance",
           to_string(app) => %{
             "ui" => %{
               "theme" => %{"instance_name" => name},
               # `saved` as well, as skipping the page also makes it `done`
               "instance_setup" => %{"done" => true, "saved" => true}
             },
             "invite_only" => invite_only
           },
           "Elixir.Bonfire.Common.Localise.Cldr" => %{"default_locale" => language}
         }
         |> put_federation(federation)}
    end
  end

  defp to_settings(_), do: {:error, :missing_choices}

  defp put_federation(settings, nil), do: settings

  defp put_federation(settings, mode),
    do: Map.put(settings, "activity_pub", %{"instance" => %{"federating" => mode}})
end
