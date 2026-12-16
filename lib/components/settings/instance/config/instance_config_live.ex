defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceConfigLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:advanced_configuration,
    name: l("General configuration"),
    parent: :advanced,
    link: "/settings/instance/configuration",
    scopes: [:instance],
    order: 1,
    access: [edit: :configure, read: :edit]
  )

  # most keys on this tab need `:configure`, so instance moderators (`:edit`) see it read-only; the banner and icon, which let them in, are uploaded on the generated Identity page
  Settings.declare_instance_tab(:configuration, access: [edit: :configure, read: :edit])

  prop selected_tab, :any

  prop uploads, :any,
    default: %{
      icon: %Phoenix.LiveView.UploadConfig{ref: "a1"},
      image: %Phoenix.LiveView.UploadConfig{ref: "a2"}
    }

  # The federation mode, "Require authentication from federated servers" and the signature algorithms are on the federation extension's own settings page (`Bonfire.Federate.ActivityPub.Web.FederationModeLive`, also used by the user safety page).

  # the performance editors that can go back to what the deployment configures: `{role, name, module, confirmation}`
  defp resets do
    [
      {"oban_throughput_reset", l("Background work"), "Bonfire.Common.ObanPresets",
       l(
         "Put every queue back to the default limits? This takes effect immediately, for the whole instance."
       )},
      {"instance_tuning_reset", l("Server resources"),
       "Bonfire.Common.Settings.Calm.InstanceTuning",
       l(
         "Put every performance setting back to what this deployment configures by default, without tuning? This takes effect immediately, for the whole instance."
       )}
    ]
  end
end
