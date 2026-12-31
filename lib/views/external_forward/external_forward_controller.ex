defmodule Bonfire.UI.Me.ExternalForwardController do
  @moduledoc "The page a form post goes through when it ends at another site or app. See `Bonfire.UI.Common.ExternalForward`."
  use Bonfire.UI.Common.Web, :controller
  alias Bonfire.UI.Common.ExternalForward
  alias Bonfire.UI.Common.Plugs.ContentSecurityPolicy
  alias Bonfire.UI.Me.ConfirmLinkLive

  def show(conn, _params) do
    case ExternalForward.take_target(conn) do
      {target, conn} when is_binary(target) ->
        conn
        # the target can carry a sign-in code
        |> put_resp_header("cache-control", "no-store")
        |> put_resp_header("referrer-policy", "no-referrer")
        # the page has no form, and WebKit may still count the forward as part of the form post that led here
        |> ContentSecurityPolicy.delete_directive("form-action")
        |> live_render(ConfirmLinkLive,
          session: %{
            "title" => l("Continue"),
            "intro" => l("If you aren't taken there automatically, press the button."),
            "button" => l("Continue"),
            "forward_to" => target
          }
        )

      # opened directly, or a second time
      {_, conn} ->
        redirect_to(conn, "/")
    end
  end
end
