defmodule Bonfire.UI.Me.SettingsNestedSectionsTest do
  @moduledoc """
  A generated settings page renders the categories below it as sections, nested as deep as the tree goes, each under a heading. A category with a page of its own (`page: true`) shows its heading, description and a link to that page, and no rows.

  The categories are planted in the registry's cached data (and the original put back), as `Bonfire.Common.SecretSettingsTest` plants a secret key.
  """
  use Bonfire.UI.Me.ConnCase, async: false
  @moduletag :ui

  alias Bonfire.Common.ConfigSettingsRegistry

  defmodule Probe do
    use Bonfire.Common.Settings
    use Bonfire.Common.Localise

    Settings.declare_settings_category(:ui_probe_page,
      name: l("Probe page"),
      description: l("A page of probes.")
    )

    Settings.declare_settings_category(:ui_probe_section,
      name: l("Probe section"),
      description: l("A section of probes."),
      parent: :ui_probe_page
    )

    Settings.declare_settings_category(:ui_probe_deeper,
      name: l("Probe deeper"),
      parent: :ui_probe_section
    )

    Settings.declare_settings_category(:ui_probe_sub,
      name: l("Probe sub page"),
      description: l("Has a page of its own."),
      parent: :ui_probe_page,
      page: true
    )

    # two categories each naming the other as parent: neither has a way up to a root
    Settings.declare_settings_category(:ui_probe_cycle_a,
      name: l("Probe cycle A"),
      parent: :ui_probe_cycle_b
    )

    Settings.declare_settings_category(:ui_probe_cycle_b,
      name: l("Probe cycle B"),
      parent: :ui_probe_cycle_a
    )

    def probes do
      Settings.declare_and_get(
        [category: :ui_probe_page, name: l("Page own row"), scopes: [:user], type: :integer],
        [:ui_probe, :own],
        nil
      )

      Settings.declare_and_get(
        [category: :ui_probe_section, name: l("Section row"), scopes: [:user], type: :integer],
        [:ui_probe, :section],
        nil
      )

      Settings.declare_and_get(
        [category: :ui_probe_deeper, name: l("Deeper row"), scopes: [:user], type: :integer],
        [:ui_probe, :deeper],
        nil
      )

      Settings.declare_and_get(
        [category: :ui_probe_sub, name: l("Sub page row"), scopes: [:user], type: :integer],
        [:ui_probe, :sub],
        nil
      )

      Settings.declare_and_get(
        [category: :ui_probe_cycle_a, name: l("Cycle row"), scopes: [:user], type: :integer],
        [:ui_probe, :cycle],
        nil
      )
    end
  end

  setup do
    original = ConfigSettingsRegistry.cached_data()
    probe = ConfigSettingsRegistry.prepare_data_for_cache([{:bonfire_ui_me, [Probe]}])

    :persistent_term.put(
      ConfigSettingsRegistry,
      Enum.reduce(
        [:settings, :categories, :category_tree],
        Map.put(original, :stamp, probe.stamp),
        fn key, data -> Map.update(data, key, probe[key], &Map.merge(&1, probe[key])) end
      )
    )

    on_exit(fn -> :persistent_term.put(ConfigSettingsRegistry, original) end)
    :ok
  end

  defp page(category) do
    render_component(Bonfire.UI.Me.SettingsViewLive,
      id: "generated_settings",
      category: category,
      scope: :user
    )
    |> Floki.parse_document!()
  end

  test "the page shows its own rows, and a section under a heading with its rows" do
    document = page(:ui_probe_page)

    assert Floki.text(Floki.find(document, "[data-role=generated_settings]")) =~ "Page own row"

    assert [_] =
             Floki.find(
               document,
               "section#ui_probe_section[aria-labelledby=ui_probe_section-heading]"
             )

    assert [heading] =
             Floki.find(document, "section#ui_probe_section > h3#ui_probe_section-heading")

    assert Floki.text(heading) =~ "Probe section"
    assert Floki.text(Floki.find(document, "section#ui_probe_section")) =~ "Section row"
  end

  test "a section inside a section has the next heading level and its own rows" do
    document = page(:ui_probe_page)

    assert [heading] =
             Floki.find(document, "section#ui_probe_section section#ui_probe_deeper > h4")

    assert Floki.text(heading) =~ "Probe deeper"
    assert Floki.text(Floki.find(document, "section#ui_probe_deeper")) =~ "Deeper row"
    refute Floki.text(Floki.find(document, "section#ui_probe_deeper")) =~ "Section row"
  end

  test "a category with a page of its own is a heading, its description and a link, with no rows" do
    document = page(:ui_probe_page)

    assert [heading] = Floki.find(document, "section#ui_probe_sub > h3")
    assert Floki.text(heading) =~ "Probe sub page"
    assert Floki.text(Floki.find(document, "section#ui_probe_sub")) =~ "Has a page of its own."

    assert [_] =
             Floki.find(document, "section#ui_probe_sub a[href='/settings/user/ui_probe_sub']")

    refute Floki.text(document) =~ "Sub page row"
  end

  test "the page that link leads to has the category's rows" do
    assert Floki.text(page(:ui_probe_sub)) =~ "Sub page row"
  end

  describe "the row a search result links to" do
    defp page(category, highlight) do
      render_component(Bonfire.UI.Me.SettingsViewLive,
        id: "generated_settings",
        category: category,
        scope: :user,
        __context__: %{current_params: %{"highlight" => highlight}}
      )
      |> Floki.parse_document!()
    end

    defp highlighted(document), do: Floki.find(document, ".highlighted")

    defp row(keys), do: "form[data-scope=#{Bonfire.UI.Common.DeclaredSettingLive.dom_id(keys)}]"

    test "has the highlight class and the anchor, and no other row has either" do
      document =
        page(:ui_probe_page, Bonfire.UI.Common.DeclaredSettingLive.dom_id(row_keys(:own)))

      assert [_] = Floki.find(document, "#{row(row_keys(:own))}.highlighted")
      assert [_] = highlighted(document)
      assert [_] = Floki.find(document, "#highlighted")
      assert [_] = Floki.find(document, "#{row(row_keys(:own))} #highlighted")
    end

    test "a row in a nested section highlights too" do
      document =
        page(:ui_probe_page, Bonfire.UI.Common.DeclaredSettingLive.dom_id(row_keys(:deeper)))

      assert [_] =
               Floki.find(
                 document,
                 "section#ui_probe_deeper #{row(row_keys(:deeper))}.highlighted"
               )

      assert [_] = highlighted(document)
      assert [_] = Floki.find(document, "#highlighted")
    end

    test "without the param, or with an unknown value, nothing is highlighted" do
      for document <- [page(:ui_probe_page), page(:ui_probe_page, "setting-no-such-row")] do
        assert [] = highlighted(document)
        assert [] = Floki.find(document, "#highlighted")
        # control: the rows are there
        assert [_] = Floki.find(document, row(row_keys(:own)))
      end
    end

    defp row_keys(name) do
      category = %{own: :ui_probe_page, deeper: :ui_probe_deeper}[name]
      [{keys, _declaration, _access}] = ConfigSettingsRegistry.in_category(category, :user)
      keys
    end
  end

  test "a category in a parent cycle gets no page of its own" do
    account = fake_account!()
    user = fake_user!(account)

    conn(user: user, account: account)
    |> visit("/settings/user/ui_probe_cycle_a")
    |> assert_path("/settings/user/ui_probe_cycle_a")
    |> refute_has("[data-role=generated_settings]")
    # the extension page renders instead (the slug names no extension, so it has nothing to list)
    |> assert_has("p", text: "No settings available for this extension.")
  end
end
