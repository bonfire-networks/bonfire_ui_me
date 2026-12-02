defmodule Bonfire.UI.Me.Plugs.InstanceConfigureRequired do
  @moduledoc """
  Halts unless the current account may configure the instance (`Bonfire.Common.Settings.can_configure_instance?/2`, the check instance settings are saved with).

  With `as_guest: true` the request then carries on as a visitor: the signed-in user and account are taken out of the request's assigns (the session keeps them), so the page and its root layout render as a guest sees them, with the instance's look rather than the admin's own. The site design preview uses it.
  """

  use Bonfire.UI.Common.Web, :plug

  def init(opts), do: opts

  def call(conn, opts) do
    if Bonfire.Common.Settings.can_configure_instance?(conn.assigns) do
      if opts[:as_guest], do: as_guest(conn), else: conn
    else
      conn
      |> assign_flash(
        :error,
        l("That page is only accessible to people who can configure this instance.")
      )
      |> redirect_to(path(:home))
      |> halt()
    end
  end


  # the request's own copy of who is signed in, so the root layout (theme, accent, `data-user`) renders for a visitor
  defp as_guest(conn) do
    conn
    |> assign(:current_user, nil)
    |> assign(:current_user_id, nil)
    |> assign(:current_account, nil)
    |> assign(:current_account_id, nil)
    |> then(fn conn ->
      case conn.assigns[:__context__] do
        %{} = context ->
          assign(
            conn,
            :__context__,
            Map.drop(context, [:current_user, :current_user_id, :current_account, :current_account_id])
          )

        _ ->
          conn
      end
    end)
  end
end
