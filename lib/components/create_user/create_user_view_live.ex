defmodule Bonfire.UI.Me.CreateUserViewLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop form, :any
  prop suggested_name, :string, default: ""

  # "organisation" makes this an org shared-user profile (shows the label field, carried through on submit); nil/otherwise is a personal profile
  prop type, :string, default: nil
  prop label, :string, default: nil

  # the account's existing personas, for choosing the org's first co-manager (see create_user_view_live.sface)
  prop account_users, :list, default: []

  @doc "What people say they have read before joining, as `{{path, name}, text before it}`: the code of conduct, and the community rules and privacy policy where the instance has them."
  def documents_to_read do
    documents =
      [
        {"/conduct", l("Code of Conduct")},
        # the rules are the group's own, while the code of conduct is Bonfire's until someone replaces it
        maybe_apply(Bonfire.CommunityRules, :any_rules?, [], fallback_return: false) &&
          {"/rules", l("Community Rules")},
        !empty?(Config.get([:terms, :privacy])) && {"/privacy", l("Privacy Policy")}
      ]
      |> Enum.filter(& &1)

    last = length(documents) - 1

    documents
    |> Enum.with_index()
    |> Enum.map(fn
      {document, 0} -> {document, ""}
      {document, ^last} -> {document, " " <> l("and") <> " "}
      {document, _} -> {document, ", "}
    end)
  end

  @doc "Default label for the optional extra-consent checkbox (used when the instance enables it via `[:terms, :extra_consent]` set to `true`)."
  def default_extra_consent_text,
    do:
      l(
        "I am aware that political opinions may be revealed through my participation and contributions; I expressly consent to this processing."
      )

  @doc """
  The checkbox label to show during signup, or `nil` when the extra consent is disabled.

  The switch is `[:terms, :extra_consent_enabled]`, apart from the text in `[:terms, :extra_consent]`, so that switching it off doesn't lose a custom text. An instance that never used the switch has only the second one, which then says both: `nil`, `false` or `""` is disabled, `true` the `default_extra_consent_text/0`, and any other string a custom text.
  """
  def extra_consent_text do
    case Config.get([:terms, :extra_consent_enabled], nil) do
      off when off in [false, "false"] -> nil
      on when on in [true, "true"] -> custom_or_default_consent_text()
      _ -> if stored_extra_consent(), do: custom_or_default_consent_text()
    end
  end

  defp custom_or_default_consent_text do
    case extra_consent_custom_text() do
      "" -> default_extra_consent_text()
      text -> text
    end
  end

  defp stored_extra_consent do
    case Config.get([:terms, :extra_consent], nil) do
      value when value in [nil, "nil", false, "false", ""] -> nil
      value when value in [true, "true"] -> true
      text when is_binary(text) -> text
      _ -> nil
    end
  end

  @doc "Whether the optional extra-consent checkbox should be shown and required during signup."
  def extra_consent_enabled?, do: extra_consent_enabled?(extra_consent_text())

  @doc "Same as `extra_consent_enabled?/0` but reuses an already-resolved `extra_consent_text/0` value to avoid re-reading the setting."
  def extra_consent_enabled?(resolved_text), do: not is_nil(resolved_text)

  @doc "The instance's own extra-consent text, also while the checkbox is off, or `\"\"` when it uses the default one. Pre-fills the Terms editor, so the default text isn't echoed there."
  def extra_consent_custom_text do
    case stored_extra_consent() do
      text when is_binary(text) -> text
      _ -> ""
    end
  end
end
