defmodule Bonfire.UI.Me.TermsSettingsTest do
  @moduledoc "Each document of Terms & policies saves on its own, and the extra sign-up consent has a switch, with its text while it is on."
  # not async: instance settings are mirrored in the app's env, which tests share
  use Bonfire.UI.Me.ConnCase, async: false

  alias Bonfire.Common.Config
  alias Bonfire.UI.Me.CreateUserViewLive

  @path "/settings/instance/terms"

  setup do
    terms = Config.get([:terms])

    on_exit(fn ->
      if is_nil(terms), do: Config.delete([:terms]), else: Config.put([:terms], terms)
    end)

    account = fake_account!()
    {:ok, conn: conn(user: fake_admin!(account), account: account)}
  end

  test "saving one document shows it in its row and leaves the others", %{conn: conn} do
    conn
    |> visit(@path)
    |> wait_async()
    |> fill_in("Privacy policy", with: "We keep little.")
    |> within("[data-scope$=privacy]", &click_button(&1, "Save"))
    |> assert_has("#terms-documents summary", text: "We keep little.")
    |> fill_in("Terms of use / code of conduct", with: "Be kind.")
    |> within("[data-scope$=conduct]", &click_button(&1, "Save"))
    |> assert_has("#terms-documents summary", text: "Be kind.")
    |> assert_has("#terms-documents summary", text: "We keep little.")

    assert Config.get([:terms, :privacy]) == "We keep little."
    assert Config.get([:terms, :conduct]) == "Be kind."
  end

  test "the consent switch turns the checkbox on with the default text, shows its text row, and turns it off",
       %{conn: conn} do
    session =
      conn
      |> visit(@path)
      |> wait_async()
      |> refute_has("#extra_consent_drill")
      |> check("Extra consent checkbox", exact: false)
      |> assert_has("#extra_consent_drill summary", text: "Default")

    assert CreateUserViewLive.extra_consent_text() ==
             CreateUserViewLive.default_extra_consent_text()

    session
    # the text row's form has a field of the same name
    |> within("#extra_consent_form", &uncheck(&1, "Extra consent checkbox", exact: false))
    |> refute_has("#extra_consent_drill")

    refute CreateUserViewLive.extra_consent_enabled?()
  end

  test "switching the consent checkbox off and on again keeps its custom text", %{conn: conn} do
    Config.put([:terms, :extra_consent], "I agree to our own terms.")

    session =
      conn
      |> visit(@path)
      |> wait_async()
      |> within("#extra_consent_form", &uncheck(&1, "Extra consent checkbox", exact: false))
      |> refute_has("#extra_consent_drill")

    refute CreateUserViewLive.extra_consent_enabled?()

    session
    |> within("#extra_consent_form", &check(&1, "Extra consent checkbox", exact: false))
    |> assert_has("#extra_consent_drill summary", text: "I agree to our own terms.")

    assert CreateUserViewLive.extra_consent_text() == "I agree to our own terms."
  end

  test "a blank consent text goes back to the default one, and the checkbox stays on", %{
    conn: conn
  } do
    Config.put([:terms, :extra_consent], "I agree to our own terms.")

    conn
    |> visit(@path)
    |> wait_async()
    |> within("#extra_consent_text_form", fn form ->
      form |> fill_in("Text of the checkbox", with: "") |> click_button("Save")
    end)
    |> assert_has("#extra_consent_drill summary", text: "Default")

    assert CreateUserViewLive.extra_consent_text() ==
             CreateUserViewLive.default_extra_consent_text()
  end
end
