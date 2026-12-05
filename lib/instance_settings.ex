defmodule Bonfire.UI.Me.InstanceSettings do
  @moduledoc """
  Who may open each tab of the instance settings (`/settings/instance/<tab>`), and whether they may change it or only look.

  Each extension declares the tabs it renders in its own `RuntimeConfig`, as a keyword list under `config :bonfire_ui_me, Bonfire.UI.Me.InstanceSettings, tabs: [...]`, so the lists from every extension merge into one:

      tabs: [
        blocks_import: [access: [edit: :block, read: :mediate]]
      ]

  A verb is anything `Bonfire.Boundaries.can?/3` takes: a verb, a list (all of them) or `{:any, verbs}`. `false` grants nothing, so a flavour can switch off a read-only view (`tabs: [blocks_import: [access: [read: false]]]`). A tab nobody declared falls back to `default_access:`, and to `[edit: :configure]` when that isn't set either.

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
    |> tab_access()
    |> access_with(context)
  end

  @doc "`access/2` for a tab nobody declared, e.g. an extension's own settings page."
  def default_access(context), do: access_with(default_access_entry(), context)

  @doc """
  Whether `context` may open any instance settings tab (`tabs` limits it to those), for the links that lead to them.
  """
  def any_access?(context, tabs \\ nil) do
    entries =
      case tabs do
        nil ->
          [default_access_entry() | Enum.map(declared_tabs(), fn {tab, _} -> tab_access(tab) end)]

        tabs ->
          Enum.map(tabs, &tab_access/1)
      end

    verbs =
      entries
      |> Enum.flat_map(fn access -> [access[:edit], access[:read]] end)
      |> Enum.flat_map(&any_verbs/1)
      |> Enum.uniq()

    # one check for all of them: holding any one verb opens at least one tab
    verbs != [] and Bonfire.Boundaries.can?(context, {:any, verbs}, :instance) == true
  end

  defp access_with(access, context) do
    cond do
      granted?(context, access[:edit]) -> :edit
      granted?(context, access[:read]) -> :read
      true -> nil
    end
  end

  defp granted?(_context, verbs) when verbs in [nil, false, []], do: false

  defp granted?(context, verbs),
    do: Bonfire.Boundaries.can?(context, verbs, :instance) == true

  defp tab_access(tab) do
    with tab when is_atom(tab) and not is_nil(tab) <- Types.maybe_to_atom!(tab),
         access when is_list(access) and access != [] <- declared_tabs()[tab][:access] do
      access
    else
      _ -> default_access_entry()
    end
  end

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
  defp any_verbs(verbs) when verbs in [nil, false], do: []
  defp any_verbs({:any, verbs}), do: List.wrap(verbs)
  defp any_verbs(verbs) when is_list(verbs), do: verbs
  defp any_verbs(verb) when is_atom(verb), do: [verb]
end
