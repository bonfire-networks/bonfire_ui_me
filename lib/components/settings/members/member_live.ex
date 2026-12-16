defmodule Bonfire.UI.Me.MemberLive do
  use Bonfire.UI.Common.Web, :stateless_component
  # TODO: move to UI.Me

  prop user, :map, required: true
  prop is_local_user, :any, default: nil
  prop counter, :string, default: 0

  # the role and status each show twice, in their column and under the name on a phone
  defp role(user) do
    if maybe_apply(Bonfire.Me.Accounts, :is_admin?, [user], fallback_return: nil) == true,
      do: :admin,
      else: :member
  end

  defp role_name(:admin, _local?), do: l("Admin")
  defp role_name(_, local?), do: if(local?, do: l("Member"), else: l("Remote user"))

  defp role_class(:admin), do: "badge-success"
  defp role_class(_), do: "badge-outline"

  defp status(user) do
    case {e(user, :ghosted_instance_wide?, nil), e(user, :silenced_instance_wide?, nil)} do
      {nil, nil} -> :loading
      {true, true} -> :blocked
      {true, _} -> :ghosted
      {_, true} -> :silenced
      _ -> :active
    end
  end

  defp status_name(:loading), do: l("loading")
  defp status_name(:blocked), do: l("Blocked")
  defp status_name(:ghosted), do: l("Ghosted")
  defp status_name(:silenced), do: l("Silenced")
  defp status_name(:active), do: l("Active")

  defp status_class(:loading), do: "badge-ghost"
  defp status_class(:blocked), do: "badge-error"
  defp status_class(status) when status in [:ghosted, :silenced], do: "badge-warning"
  defp status_class(:active), do: "badge-info"
end
