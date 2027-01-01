defmodule Bonfire.UI.Me.InstanceSetupHeaderLive do
  @moduledoc "The top of each page of setting up a new instance (`Bonfire.UI.Me.InstanceSetupLive` and the ones after it): back, skip, and how far along it is. The number of pages is only here, so adding one changes a single place."
  use Bonfire.UI.Common.Web, :stateless_component

  @total 3

  @doc "What the ids of its link and button start with."
  prop id, :string, required: true

  @doc "Which page this is, from 1."
  prop step, :integer, required: true

  @doc "The address of the page before, none on the first."
  prop back, :string, default: nil

  @doc "The event sent by Skip, none where there is nothing to skip."
  prop skip, :string, default: nil

  prop skip_label, :string, default: nil

  @doc "Whether Skip has to wait, eg. for an upload. The page's event has to refuse it too, as the button can still be pressed."
  prop skip_waits, :boolean, default: false

  defp total, do: @total
end
