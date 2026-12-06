defmodule Bonfire.UI.Me.InstanceSettings do
  @moduledoc """
  Who may open each tab of the instance settings (`/settings/instance/<tab>`), and whether they may change it or only look.

  Each extension declares the tabs it renders in its own `RuntimeConfig`, as a keyword list under `config :bonfire_ui_me, Bonfire.UI.Me.InstanceSettings, tabs: [...]`, so the lists from every extension merge into one:

      tabs: [
        blocks_import: [access: [edit: :block, read: :mediate]]
      ]

  A verb is anything `Bonfire.Boundaries.can?/3` takes: a verb, a list (all of them) or `{:any, verbs}`. `false` grants nothing, so a flavour can switch off a read-only view (`tabs: [blocks_import: [access: [read: false]]]`). A tab that is a declared settings category (a generated page) opens by its keys' own `access:`, aggregated when the registry is built (`Bonfire.Common.ConfigSettingsRegistry.category_access/1`); a tab declared with `Bonfire.Common.Settings.declare_instance_tab/2` on its own module opens by that declaration, before any row. Any other tab nobody declared falls back to `default_access:`, and to `[edit: :configure]` when that isn't set either.

  The page, both navs and the user menu read this. The writes check their own verbs too: `Bonfire.Common.Settings` each key's `access:` `edit:` verb (`:configure` for a key without one), and each component's handler its own.

  See `team-docs/plans/instance-settings-access.md`.
  """
  use Bonfire.Common.Utils

  @fallback_access [edit: :configure]

  @doc """
  `:edit` when `context` (a socket, assigns or a user) may change the instance settings tab `tab`, `:read` when it may only look at it, `nil` when it may not open it.

  `tab` is the segment after `/settings/instance/` (after `boundaries/`, e.g. `"roles"`), a string or an atom. A string that is not an existing atom is a tab nobody declared, and gets `default_access:`.
  """
  def access(context, tab) do
    tab
    |> page_access()
    |> access_with(context)
  end

  @doc "`access/2` for a tab nobody declared, e.g. an extension's own settings page."
  def default_access(context),
    do: default_access_entry() |> alternatives() |> access_with(context)

  @doc """
  Whether `context` may open any instance settings tab (`tabs` limits it to those), for the links that lead to them.
  """
  def any_access?(context, tabs \\ nil) do
    verbs =
      (tabs || all_tabs())
      |> Enum.map(&page_access/1)
      |> Enum.flat_map(fn access -> access[:edit] ++ access[:read] end)
      |> Enum.flat_map(&any_verbs/1)
      |> Enum.uniq()

    # one check for all of them: holding any one verb opens at least one tab
    verbs != [] and Bonfire.Boundaries.can?(context, {:any, verbs}, :instance) == true
  end

  # `access` is `[edit: alternatives, read: alternatives]`, holding one alternative being enough
  defp access_with(access, context) do
    cond do
      granted?(context, access[:edit]) -> :edit
      granted?(context, access[:read]) -> :read
      true -> nil
    end
  end

  # asked as a declared key's write is (`ensure_admin_check: true`), so a page and its save agree (decided 5 December 2026)
  defp granted?(context, alternatives),
    do: Enum.any?(alternatives, &Bonfire.Common.Settings.instance_granted?(context, &1))

  # the declarations first, as they replace the config (decided 5 December 2026): `branding` opens by its category's keys until renamed `:identity`, and a tab's declaration wins over a `tabs:` row left behind
  defp page_access(tab) do
    slug = Types.maybe_to_atom!(tab)

    case category_access(slug) do
      nil ->
        (declared_tab_access(slug) || configured_access(slug) || default_access_entry())
        |> alternatives()

      access ->
        access
    end
  end

  defp category_access(slug) when is_atom(slug) and not is_nil(slug),
    do: Bonfire.Common.ConfigSettingsRegistry.category_access(slug)

  defp category_access(_), do: nil

  # a missing `edit:` is `:configure`, as for a key, so admins can still edit a tab declared with only `read:` (decided 6 December 2026)
  defp declared_tab_access(slug) when is_atom(slug) and not is_nil(slug) do
    case Bonfire.Common.ConfigSettingsRegistry.instance_tab_access(slug) do
      access when is_list(access) -> Keyword.put_new(access, :edit, :configure)
      _ -> nil
    end
  end

  defp declared_tab_access(_), do: nil

  # a list of verbs (all needed) or `{:any, verbs}` is one alternative; `false` grants nothing
  defp alternatives(access),
    do: [edit: alternative(access[:edit]), read: alternative(access[:read])]

  defp alternative(verbs) when verbs in [nil, false, []], do: []
  defp alternative(verbs), do: [verbs]

  defp configured_access(tab) when is_atom(tab) and not is_nil(tab) do
    case declared_tabs()[tab][:access] do
      access when is_list(access) and access != [] -> access
      _ -> nil
    end
  end

  defp configured_access(_), do: nil

  # `nil` stands for a tab nobody declared (`default_access:`)
  defp all_tabs,
    do:
      [nil] ++
        Keyword.keys(declared_tabs()) ++
        Bonfire.Common.ConfigSettingsRegistry.instance_tabs() ++
        Map.keys(Bonfire.Common.ConfigSettingsRegistry.categories())

  # read in the function body, so a test can override it for its own process
  defp declared_tabs do
    Config.get([__MODULE__, :tabs], [],
      name: l("Instance settings tabs"),
      description: l("Which roles may open each instance settings tab, from every extension.")
    )
  end

  defp default_access_entry do
    case Config.get([__MODULE__, :default_access], nil,
           name: l("Instance settings default access"),
           description: l("Who may open an instance settings tab no extension declared.")
         ) do
      access when is_list(access) and access != [] -> access
      _ -> @fallback_access
    end
  end

  # the verbs that would grant something, for a single `{:any, _}` check
  defp any_verbs({:any, verbs}), do: List.wrap(verbs)
  defp any_verbs(verbs) when is_list(verbs), do: verbs
  defp any_verbs(verb) when is_atom(verb), do: [verb]
end
