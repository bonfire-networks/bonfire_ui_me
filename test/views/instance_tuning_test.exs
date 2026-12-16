defmodule Bonfire.UI.Me.InstanceTuningTest do
  use Bonfire.UI.Me.ConnCase, async: false

  alias Bonfire.Common.Config
  alias Bonfire.Common.Settings.Calm.InstanceTuning

  @path "/settings/instance/configuration"

  setup do
    account = fake_account!()
    admin = fake_admin!(account)

    # The tuning surface persists through the instance-scope Settings funnel, which mirrors
    # into GLOBAL Application env — and that is NOT rolled back by the Ecto sandbox. So clear
    # the leaf keys both before and after each test, making these async:false tests immune to
    # ordering leaks (e.g. a preset pick's `clear_field` leaves `knobs: ""`, and the next
    # write deep-merges its map into that stale scalar → an empty `current_knobs()`).
    #
    # NB: these settings live under InstanceTuning's OWN otp_app (resolved via `keys_tree`),
    # not the top-level app that `Config.delete/1` assumes — so pass the app explicitly, or
    # the delete silently no-ops against the wrong app and the leak survives.
    [otp_app | _] = Config.keys_tree(InstanceTuning)

    clear_tuning_settings = fn ->
      Config.delete([InstanceTuning, :preset], otp_app)
      Config.delete([InstanceTuning, :knobs], otp_app)
      Config.delete([InstanceTuning, :overrides], otp_app)
      InstanceTuning.reset_baseline()
    end

    clear_tuning_settings.()

    # a known baseline so preset/toggle transforms have something to work over
    # (the test env uses the DisabledApplier — no ALTER SYSTEM ever reaches the test DB)
    InstanceTuning.put_baseline(%{work_mem: 65_536, jit: "on", autovacuum_vacuum_cost_limit: 200})

    on_exit(clear_tuning_settings)

    {:ok, conn: conn(user: admin, account: account)}
  end

  test "an admin sees the tuning preset cards, override toggles and the advanced knob editor", %{
    conn: conn
  } do
    conn
    |> visit(@path)
    |> wait_async()
    |> assert_has("[data-role=instance_tuning]")
    |> assert_has("[data-role=tuning_preset]", text: "Eco")
    |> assert_has("[data-role=tuning_preset]", text: "Turbo")
    |> assert_has("[data-role=tuning_override_group]", text: "Keep the database lean")
    |> assert_has("[data-role=instance_tuning_advanced]")
    |> assert_has("[data-role=tuning_knob_row]", text: "Query working memory")
  end

  test "picking a preset persists it", %{conn: conn} do
    conn
    |> visit(@path)
    |> wait_async()
    |> within("[data-role=instance_tuning]", fn session ->
      choose(session, "Eco", exact: false)
    end)

    assert InstanceTuning.current_preset() == :eco
  end

  test "toggling an override persists it without changing the preset", %{conn: conn} do
    conn
    |> visit(@path)
    |> wait_async()
    |> within("[data-role=instance_tuning]", fn session ->
      check(session, "Keep the database lean", exact: false)
    end)

    # the UI funnel persisted the toggle
    assert InstanceTuning.current_overrides()[:lean_database] == true

    # effective-value composition is asserted with the toggle primed IN THIS process
    # (test-env Config.get reads the process tree first — the LV process's settings
    # writes aren't reliably visible here; the reducer itself is pinned in calm_test.exs)
    # the process key starts with the otp_app, as `Config.get` looks it up (`Config.keys_tree/1`)
    overrides_key = Config.keys_tree([InstanceTuning, :overrides])

    # the primed value wins over the persisted one (`true` above), so the key is the one read
    Process.put(overrides_key, %{lean_database: false})
    assert InstanceTuning.current_overrides()[:lean_database] == false

    Process.put(overrides_key, %{lean_database: true})
    assert InstanceTuning.effective()[:autovacuum_vacuum_cost_limit] == 2000
  end

  test "editing an advanced knob switches to the custom preset and stores the value", %{
    conn: conn
  } do
    conn
    |> visit(@path)
    |> wait_async()
    |> within("[data-role=instance_tuning_advanced]", fn session ->
      # human label (the row's full label text also carries the unit suffix); value is in MB
      fill_in(session, "Query working memory", with: "32", exact: false)
    end)

    assert InstanceTuning.current_preset() == :custom
    assert InstanceTuning.current_knobs()[:work_mem] == 32
  end

  test "the read-only Cache size row shows the effective cap from Config", %{conn: conn} do
    Config.put(:cache_max_entries, 7_777)
    on_exit(fn -> Config.delete(:cache_max_entries) end)

    conn
    |> visit(@path)
    |> wait_async()
    |> assert_has("[data-role=tuning_boot_row]", text: "Cache size")
    |> assert_has("[data-role=tuning_boot_row]", text: "7777")
  end

  describe "reset to defaults" do
    setup do
      {:ok, _} =
        Bonfire.Common.Settings.put([InstanceTuning, :preset], :eco,
          scope: :instance,
          skip_boundary_check: true
        )

      assert InstanceTuning.current_preset() == :eco
      :ok
    end

    test "an admin puts the preset back to the default", %{conn: conn} do
      reset_on_page(conn)
    end

    test "a member whose role holds :configure, without the admin flag, puts the preset back to the default" do
      account = fake_account!()
      user = Bonfire.Me.Fake.instance_role!(fake_user!(account), :configure)

      reset_on_page(conn(user: user, account: account))
    end

    test "a member whose role holds another verb can't reset, even by sending the event" do
      account = fake_account!()
      user = Bonfire.Me.Fake.instance_role!(fake_user!(account), :edit)

      conn(user: user, account: account)
      |> visit(@path)
      |> wait_async()
      |> unwrap(fn view ->
        render_click(view, "Bonfire.Common.Settings:calm_reset", %{
          "module" => "Bonfire.Common.Settings.Calm.InstanceTuning"
        })
      end)
      |> assert_has("[role=alert]", text: "Sorry, you cannot change these settings")

      assert InstanceTuning.current_preset() == :eco
    end
  end

  # clicks the tuning section's reset as `conn`'s user, and checks the preset is back to the default
  defp reset_on_page(conn) do
    conn
    |> visit(@path)
    |> wait_async()
    |> within("[data-role=instance_tuning_reset]", fn session ->
      click_button(session, "[data-role=calm_reset]", "Reset to defaults")
    end)

    assert InstanceTuning.current_preset() == :default
  end
end
