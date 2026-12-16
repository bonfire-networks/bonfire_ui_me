defmodule Bonfire.UI.Me.AuthLayoutLive do
  @moduledoc "Shared shell for the auth views. `[:ui, :auth, :layout]` picks one of the layouts the flavour lists in `[:ui, :auth_layouts]`: \"minimal\" (the guest board, default) or \"two_panels\"."
  use Bonfire.UI.Common.Web, :stateless_component

  # a group of the Identity page (see `Bonfire.UI.Common.GuestBoardLive`)
  Bonfire.Common.Settings.declare_settings_category(:identity_auth,
    name: l("Sign-in & sign-up"),
    parent: :identity,
    order: 5
  )

  @doc "DOM id of the sheet."
  prop id, :string, default: "auth"

  @doc "Which auth page this is, so the masthead leaves out its own action."
  prop page, :atom, default: nil

  @doc "The page's heading. Leave it out when the page renders its own."
  prop title, :string, default: nil

  @doc "`:form` (580px) or `:page` (720px)."
  prop size, :atom, default: :form

  slot default

  @doc "The sign-in pages' layout, `\"minimal\"` or `\"two_panels\"`: the one stored if the flavour offers it (`layouts/0`), otherwise `\"minimal\"`."
  def layout do
    # as text: a value saved before the declaration is an atom
    stored =
      Config.declare_and_get(
        [
          category: :identity_auth,
          order: 1,
          name: l("Login / Signup page layout"),
          description: l("Choose the layout template used for the login and signup pages."),
          scopes: [:instance],
          access: [read: :edit],
          # the flavour lists the layouts it offers
          type: {:enum_from, [:ui, :auth_layouts]},
          labels: %{"minimal" => l("Minimal"), "two_panels" => l("Two panels")}
        ],
        [:ui, :auth, :layout],
        :minimal
      )
      |> to_string()

    # a layout stored where the flavour offered it reads as the default once the flavour doesn't
    if stored in layouts(), do: stored, else: "minimal"
  end

  @doc "The layout setting's declaration, translated, for the Auth tab's hand-written select to take its options and its no-choice rule from (`Bonfire.UI.Common.DeclaredSettingLive.options/1` and `row_widget/1`)."
  def layout_declaration do
    [:ui, :auth, :layout]
    |> Config.keys_tree()
    |> Bonfire.Common.ConfigSettingsRegistry.declaration()
    |> Bonfire.Common.ConfigSettingsRegistry.localise()
  end

  @doc "The sign-in page layouts this instance's flavour offers (`[:ui, :auth_layouts]`), as text."
  def layouts,
    do: Config.get([:ui, :auth_layouts], ["minimal"]) |> List.wrap() |> Enum.map(&to_string/1)

  @doc "The wordmark shown in the two panels layout, if any."
  def branding_image,
    do:
      Config.declare_and_get(
        [
          category: :identity_auth,
          order: 3,
          name: l("Project branding image"),
          description: l("A PNG wordmark or project name image for the login and signup pages."),
          scopes: [:instance],
          access: [read: :edit],
          type: :image
        ],
        [:ui, :auth, :project_branding_image],
        nil
      )

  @doc "The logo of the sign-in pages, if any (the instance icon otherwise)."
  def logo,
    do:
      Config.declare_and_get(
        [
          category: :identity_auth,
          order: 2,
          name: l("Auth page logo"),
          description: l("A logo for the login and signup pages, in place of the instance icon."),
          scopes: [:instance],
          access: [read: :edit],
          type: :image
        ],
        [:ui, :auth, :logo],
        nil
      )
end
