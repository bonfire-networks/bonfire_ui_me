defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceConfigLive do
  use Bonfire.UI.Common.Web, :stateless_component

  # instance moderators hold `:edit` and may change the banner
  Settings.declare_instance_tab(:configuration, access: [edit: {:any, [:configure, :edit]}])

  prop selected_tab, :any

  prop uploads, :any,
    default: %{
      icon: %Phoenix.LiveView.UploadConfig{ref: "a1"},
      image: %Phoenix.LiveView.UploadConfig{ref: "a2"}
    }

  # The federation mode, "Require authentication from federated servers" and the signature algorithms are on the federation extension's own settings page (`Bonfire.Federate.ActivityPub.Web.FederationModeLive`, also used by the user safety page).
end
