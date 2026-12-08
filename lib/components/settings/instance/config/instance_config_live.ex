defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceConfigLive do
  use Bonfire.UI.Common.Web, :stateless_component

  # most keys on this tab need `:configure`, so instance moderators (`:edit`) see it read-only; the banner and icon, which let them in, are uploaded above the page's fieldset (`InstanceConfigUploadsLive`), as on the branding tab (decided 8 December 2026)
  Settings.declare_instance_tab(:configuration, access: [edit: :configure, read: :edit])

  prop selected_tab, :any

  prop uploads, :any,
    default: %{
      icon: %Phoenix.LiveView.UploadConfig{ref: "a1"},
      image: %Phoenix.LiveView.UploadConfig{ref: "a2"}
    }

  # The federation mode, "Require authentication from federated servers" and the signature algorithms are on the federation extension's own settings page (`Bonfire.Federate.ActivityPub.Web.FederationModeLive`, also used by the user safety page).
end
