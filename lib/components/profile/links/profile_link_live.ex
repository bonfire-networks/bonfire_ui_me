defmodule Bonfire.UI.Me.ProfileLinkLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop class, :any, default: nil

  prop href, :string, default: nil
  prop text, :string, default: nil

  prop metadata, :any, default: nil
  # the user the link is shown for: it counts as verified only when the metadata lists them
  prop user_id, :any, default: nil
  prop show_icon, :boolean, default: true
  prop show_destination, :boolean, default: false

  data verified, :boolean, default: false

  @doc false
  def render(assigns) do
    assigns
    |> assign(:verified, verified?(assigns[:metadata], assigns[:user_id]))
    |> render_sface()
  end

  @doc """
  Whether a link's metadata says it is verified for the user with `user_id`.

  Limitation: a link verified before the metadata listed users counts for nobody (see `Bonfire.Social.Graph.Aliases.verified_for?/2`), and so does a link with no `user_id`.
  """
  def verified?(metadata, user_id) when is_binary(user_id),
    do:
      maybe_apply(Bonfire.Social.Graph.Aliases, :verified_for?, [metadata, user_id],
        fallback_return: false
      ) == true

  def verified?(_metadata, _user_id), do: false
end
