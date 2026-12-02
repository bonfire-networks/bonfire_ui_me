defmodule Bonfire.UI.Me.SiteStudioPreviewLive do
  @moduledoc """
  The site design Studio's preview (`Bonfire.UI.Me.SiteStudioLive`): the guest Home as visitors see it (`Bonfire.UI.Me.SiteStudioHomePreviewLive`), framed at desktop or phone width (`data-device` on `#site_studio`).

  Its hook reloads the frame when the Studio pushes `site_studio:reload` after a save, and keeps clicks on the preview's links from leaving it.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "The instance's address as the preview's browser bar shows it, eg. `bonfire.cafe`."
  def host, do: URI.parse(Bonfire.Common.URIs.base_url()).host
end
