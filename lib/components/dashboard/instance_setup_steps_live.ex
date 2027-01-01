defmodule Bonfire.UI.Me.InstanceSetupStepsLive do
  @moduledoc """
  "Set up your space", at the top of the dashboard: what is left to do on a new instance after its setup page (`Bonfire.UI.Me.InstanceSetupLive`), for those who can configure it. Instances that were running before there was a setup page never show it.

  The list itself is the getting-started widget's (`Bonfire.UI.Common.WidgetGettingStartedLive`, its `checklist`). A step done by one admin is done for all of them, and each can hide the list for themselves.

  A flavour can choose the steps and their order:

      config :bonfire_ui_me, Bonfire.UI.Me.InstanceSetupStepsLive, steps: [:basics, :rules, :invite]
  """
  use Bonfire.UI.Common.Web, :stateful_component

  alias Bonfire.Common.Config
  alias Bonfire.Common.Settings
  alias Bonfire.Common.Text
  alias Bonfire.Me.Users

  data show?, :boolean, default: false

  # invite last, so that the rules and the welcome message are there when people arrive
  @default_steps [
    :basics,
    :email,
    :welcome,
    :rules,
    :look,
    :audience,
    :search_engines,
    :second_admin,
    :invite
  ]

  def update(assigns, socket) do
    socket = assign(socket, assigns)

    {:ok, assign(socket, show?: show?(socket))}
  end

  # the flag first: it is read from memory, and is not there on older instances
  defp show?(socket) do
    Config.get([:ui, :instance_setup, :started]) == true and
      Settings.can_configure_instance?(socket)
  end

  @doc "What the getting-started widget needs to show these steps as its list."
  def checklist do
    %{
      steps: &steps/0,
      settings_path: [:ui, :instance_setup_steps],
      marks: :instance,
      title: l("Set up your space"),
      hide_label: l("Hide these steps"),
      finished: l("Your space is ready"),
      finished_note: l("You can change any of this in settings.")
    }
  end

  @doc "The steps, in order, each knowing whether it is already done."
  def steps do
    # read once for all of them
    saved = Settings.load_instance_settings()
    all = all_steps(saved)

    Config.get([__MODULE__, :steps], @default_steps)
    |> Enum.filter(&Keyword.has_key?(all, &1))
    |> Enum.map(&Map.put(all[&1], :key, &1))
  end

  # done when an admin saved something of their own: these settings start with Bonfire's or the flavour's values, so not being empty says nothing
  defp all_steps(saved) do
    [
      basics: %{
        title: l("Name your space, choose who can join"),
        rationale: l("Three choices to make before you invite people."),
        cta_label: l("Choose"),
        cta_path: "/settings/instance/setup",
        # not the name, which Site design saves too, without the other two choices
        done?: fn _ -> saved?(saved, [:ui, :instance_setup, :saved]) end
      },
      email: %{
        title: l("Check that email works"),
        rationale: l("New people have to confirm their email address before they can join."),
        cta_label: l("Check email"),
        cta_path: "/settings/instance/setup/invite",
        done?: fn _ -> saved?(saved, [:ui, :instance_setup, :email_works]) end
      },
      welcome: %{
        title: l("Write a welcome message"),
        rationale: l("The first thing visitors read about your space."),
        cta_label: l("Open Site design"),
        cta_path: "/settings/instance/site",
        done?: fn _ -> own_text?(saved, [:ui, :theme, :instance_welcome, :description]) end
      },
      rules: %{
        title: l("Choose your community rules"),
        rationale: l("People see them before they join, and moderators can point to them."),
        cta_label: l("Choose rules"),
        cta_path: "/settings/instance/bonfire_community_rules",
        needs: Bonfire.CommunityRules,
        done?: fn _ ->
          maybe_apply(Bonfire.CommunityRules, :any_rules?, [], fallback_return: false)
        end
      },
      look: %{
        title: l("Choose your colours and icon"),
        rationale: l("Make the space look like yours."),
        cta_label: l("Open Site design"),
        cta_path: "/settings/instance/site",
        done?: fn _ ->
          Enum.any?(
            [:accent, :instance_image, :instance_icon],
            &saved?(saved, [:ui, :theme, &1])
          )
        end
      },
      audience: %{
        title: l("Choose who sees new posts"),
        rationale: l("The audience a post starts with. People can change it each time."),
        cta_label: l("Open setting"),
        cta_path: "/settings/instance/bonfire_ui_boundaries",
        needs: Bonfire.UI.Boundaries,
        done?: fn _ -> saved?(saved, [:bonfire_boundaries, :default_boundary_preset]) end
      },
      search_engines: %{
        title: l("Decide if search engines can find posts"),
        rationale: l("A change applies to posts written after it."),
        cta_label: l("Open setting"),
        cta_path: "/settings/instance/safety_discovery",
        done?: fn _ -> saved?(saved, [Bonfire.Search.Indexer, :modularity]) end
      },
      second_admin: %{
        title: l("Add a second admin or moderator"),
        rationale: l("Until then every report comes to you, and nobody can step in when you're away."),
        cta_label: l("Choose someone"),
        cta_path: "/settings/instance/admins",
        done?: fn _ -> Users.shared_responsibility?() end
      },
      invite: %{
        title: l("Invite people"),
        rationale: l("Share a link with your group."),
        cta_label: l("Invite"),
        cta_path: "/settings/instance/setup/invite",
        # where there is no invite to make, the address is what people share
        done?: fn user ->
          saved?(saved, [:ui, :instance_setup, :address_copied]) or any_invite?(user)
        end
      }
    ]
  end

  defp saved?(settings, keys), do: ed(settings, Config.keys_tree(keys), nil) not in [nil, ""]

  # Site design saves the headline and the welcome text together, so what is saved can still be the text the space came with. Only the spacing may differ, as browsers send their own line breaks
  defp own_text?(saved, keys) do
    [otp_app | rest] = keys = Config.keys_tree(keys)
    text = ed(saved, keys, nil)

    text not in [nil, ""] and
      case Settings.Baseline.get(otp_app, rest) do
        {:ok, shipped} -> Text.normalize_whitespace(text) != Text.normalize_whitespace(shipped)
        _ -> true
      end
  end

  defp any_invite?(user) do
    case maybe_apply(Bonfire.Invite.Links, :list_paginated, [[], [current_user: user]],
           fallback_return: nil
         ) do
      %{edges: [_ | _]} -> true
      _ -> false
    end
  end
end
