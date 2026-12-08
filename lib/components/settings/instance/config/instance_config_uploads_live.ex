defmodule Bonfire.UI.Me.SettingsViewsLive.InstanceConfigUploadsLive do
  @moduledoc "The instance's banner and icon uploads, shown above the Configuration tab (`Bonfire.UI.Me.SettingsViewsLive.InstanceConfigLive`) and outside its read-only fieldset, since their keys let instance moderators in while the rest of the tab needs `:configure`."
  use Bonfire.UI.Common.Web, :stateless_component
end
