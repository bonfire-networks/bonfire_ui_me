defmodule Bonfire.UI.Me.SettingsViewsLive.TermsLive do
  use Bonfire.UI.Common.Web, :stateless_component

  Bonfire.Common.Settings.declare_settings_category(:content_terms,
    name: l("Terms & policies"),
    parent: :content,
    link: "/settings/instance/terms",
    scopes: [:instance],
    order: 9
  )

  alias Bonfire.UI.Me.CreateUserViewLive

  prop selected_tab, :any

  @doc "The instance's documents, as `{key, name, description}`, each the setting `[:terms, key]`."
  def documents do
    [
      {:conduct, l("Terms of use / code of conduct"),
       l("What people agree to when they sign up.")},
      {:privacy, l("Privacy policy"), l("How this instance handles personal data.")},
      {:impressum, l("Impressum"), l("Legal notice. With no text, no link is shown.")}
    ]
  end
end
