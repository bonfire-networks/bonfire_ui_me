defmodule Bonfire.UI.Me.InstanceSetupLive do
  @moduledoc """
  The first choices of a new instance (`/settings/instance/setup`): its colour, banner and icon, its name and language, who can join, and whether it federates. Its founder is taken here from the dashboard (`Bonfire.UI.Me.LivePlugs.OfferInstanceSetup`) until they save it or skip it.

  The look (`Bonfire.UI.Me.InstanceSetupLookLive`) is saved as it is picked, the rest together by Continue.

  It starts on the instance's current values, so it is also right when opened again later. For people who can configure the instance (`Bonfire.UI.Me.Plugs.InstanceConfigureRequired`).
  """
  use Bonfire.UI.Common.Web, :surface_live_view

  alias Bonfire.Common.Config
  alias Bonfire.Common.Localise
  alias Bonfire.Common.Settings
  alias Bonfire.UI.Common.GuestBoardLive
  alias Bonfire.UI.Me.SiteStudioLive

  on_mount {LivePlugs,
            [
              Bonfire.UI.Me.LivePlugs.LoadCurrentUser,
              Bonfire.UI.Me.LivePlugs.InstanceConfigureRequired
            ]}

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       page_title: l("Make a space for your people"),
       page: "instance_setup",
       without_sidebar: true,
       without_secondary_widgets: true,
       no_header: true,
       hide_mobile_dock: true,
       choices: current_choices(assigns(socket)[:__context__]),
       name_missing?: false,
       banner_uploading?: false,
       icon_uploading?: false,
       banner: GuestBoardLive.banner_image(),
       icon: Config.get([:ui, :theme, :instance_icon])
     )
     |> Phoenix.LiveView.attach_hook(
       :show_visitors,
       :handle_event,
       &Bonfire.UI.Me.InstanceSetup.LiveHandler.show_visitors/3
     )}
  end

  # as the form sends them, so a refused save can put back what was picked
  defp current_choices(context) do
    %{
      "name" => SiteStudioLive.instance_setting(context, [:ui, :theme, :instance_name]),
      "language" => language(),
      "invite_only" =>
        to_string(SiteStudioLive.instance_setting(context, [:invite_only], true) != false),
      "federation" =>
        to_string(Bonfire.UI.Me.SettingsViewsLive.InstanceSummaryLive.federation_mode())
    }
  end

  # until a name or language is saved nobody has set the instance up, so the founder's own language is the better guess. What is saved, not `Settings.get/3`, as a flavour can come with a name in its config
  defp language do
    saved = Settings.load_instance_settings()
    own = to_string(Localise.get_locale_id())

    set_up? =
      Enum.any?(
        [[:ui, :theme, :instance_name], [Localise.Cldr, :default_locale]],
        &(ed(saved, Config.keys_tree(&1), nil) != nil)
      )

    if not set_up? and own in Enum.map(Localise.locale_options(), &elem(&1, 0)),
      do: own,
      else: to_string(Localise.default_locale())
  end

  # what is chosen, in a sentence
  defp chosen("invite_only", "false"), do: l("Anyone can join.")
  defp chosen("invite_only", _), do: l("People join with an invite.")
  defp chosen("federation", "true"), do: l("It's connected with other communities.")
  defp chosen("federation", "false"), do: l("It isn't connected with other communities.")

  defp chosen("federation", "allowlist_only"),
    do: l("It connects only with communities you choose.")

  # the on-demand mode, which isn't among the choices, so the form sends nothing for it
  defp chosen("federation", _),
    do: l("It connects with other communities only when someone looks them up.")

  defp chosen("language", locale) do
    # not as in the list, where the name comes with how much is translated
    case Enum.find(Localise.known_locales_names_localised(), &(to_string(elem(&1, 0)) == locale)) do
      {_, name} -> l("It's in %{language}.", language: name)
      _ -> l("Language")
    end
  end

  @doc "Who can join, as the page's choices."
  def join_choices do
    [
      %{
        value: "true",
        name: l("People with an invite"),
        description: l("You share a link with the people you want.")
      },
      %{
        value: "false",
        name: l("Anyone"),
        description: l("Anyone who finds your space can make an account.")
      }
    ]
  end

  @doc "The federation modes the page offers, named as in the federation settings (`Bonfire.Federate.ActivityPub.Web.FederationModeLive`), whose on-demand mode is left out as it takes more than a line to explain. None without the federation extension, and then the page doesn't ask."
  def federation_choices do
    modes =
      maybe_apply(
        Bonfire.Federate.ActivityPub.Web.FederationModeLive,
        :federation_modes,
        [:instance],
        fallback_return: []
      )

    # the least consequential first
    for value <- ["false", "true", "allowlist_only"],
        mode <- modes,
        mode.value == value,
        do: mode
  end
end
