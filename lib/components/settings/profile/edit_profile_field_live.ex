defmodule Bonfire.UI.Me.SettingsViewsLive.EditProfileFieldLive do
  @moduledoc "One text of the profile as a folded settings row that saves on its own, as `Bonfire.UI.Common.DeclaredSettingLive` does for a setting. A profile's texts are columns, not settings, so they save through `Bonfire.Me.Profiles:save`, which changes only the field it gets."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "The field's DOM id."
  prop id, :string, required: true

  @doc "The profile's column, eg. `:summary`."
  prop field, :atom, required: true
  prop name, :string, required: true
  prop description, :string, default: nil
  prop value, :string, default: nil
  prop multiline, :boolean, default: false

  @doc "Further attributes of a single-line input (type, pattern, autocomplete…)."
  prop input_opts, :any, default: %{}
end
