defmodule Bonfire.UI.Me.AuthLayoutLive do
  @moduledoc "Shared shell for the auth views. `[:ui, :auth, :layout]` picks `:minimal` (the guest board, default) or `:two_panels`."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "DOM id of the sheet."
  prop id, :string, default: "auth"

  @doc "Which auth page this is, so the masthead leaves out its own action."
  prop page, :atom, default: nil

  @doc "The page's heading. Leave it out when the page renders its own."
  prop title, :string, default: nil

  @doc "`:form` (580px) or `:page` (720px)."
  prop size, :atom, default: :form

  slot default

  @doc "The sign-in pages' layout, `\"minimal\"` or `\"two_panels\"`."
  def layout do
    # as text: a value saved before the declaration is an atom
    to_string(
      Config.declare_and_get(
        [
          category: :identity,
          name: l("Login / Signup page layout"),
          description: l("Choose the layout template used for the login and signup pages."),
          scopes: [:instance],
          access: [read: :edit],
          type: {:enum, ~w(minimal two_panels)},
          labels: %{"minimal" => l("Minimal"), "two_panels" => l("Two panels")}
        ],
        [:ui, :auth, :layout],
        :minimal
      )
    )
  end

  @doc "The wordmark shown in the two panels layout, if any."
  def branding_image,
    do:
      Config.declare_and_get(
        [
          category: :identity,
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
          category: :identity,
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
