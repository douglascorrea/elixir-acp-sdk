defmodule ElixirAcpSdk.Features do
  @moduledoc """
  Feature gate helpers aligned with ACP Rust SDK feature names.
  """

  @granular_features [
    :unstable_cancel_request,
    :unstable_session_fork,
    :unstable_session_info_update,
    :unstable_session_list,
    :unstable_session_model,
    :unstable_session_resume,
    :unstable_session_usage
  ]

  @type feature ::
          :unstable
          | :unstable_cancel_request
          | :unstable_session_fork
          | :unstable_session_info_update
          | :unstable_session_list
          | :unstable_session_model
          | :unstable_session_resume
          | :unstable_session_usage

  @spec known_features() :: [feature()]
  def known_features, do: [:unstable | @granular_features]

  @spec granular_features() :: [feature()]
  def granular_features, do: @granular_features

  @spec normalize(term()) :: [feature()]
  def normalize(features) do
    features
    |> List.wrap()
    |> Enum.map(&normalize_feature/1)
    |> Enum.reject(&is_nil/1)
    |> expand_umbrella()
    |> Enum.uniq()
  end

  @spec enabled?(term(), feature()) :: boolean()
  def enabled?(features, feature) when is_atom(feature) do
    feature in normalize(features)
  end

  @spec requires_unstable_update?(String.t()) :: feature() | nil
  def requires_unstable_update?("session_info_update"), do: :unstable_session_info_update
  def requires_unstable_update?("usage_update"), do: :unstable_session_usage
  def requires_unstable_update?(_), do: nil

  @spec unstable_agent_method_feature(atom()) :: feature() | nil
  def unstable_agent_method_feature(:session_set_model), do: :unstable_session_model
  def unstable_agent_method_feature(:session_list), do: :unstable_session_list
  def unstable_agent_method_feature(:session_fork), do: :unstable_session_fork
  def unstable_agent_method_feature(:session_resume), do: :unstable_session_resume
  def unstable_agent_method_feature(_), do: nil

  defp normalize_feature(:unstable), do: :unstable

  defp normalize_feature(feature) when feature in @granular_features,
    do: feature

  defp normalize_feature(feature) when is_binary(feature) do
    feature
    |> String.trim()
    |> String.to_atom()
    |> normalize_feature()
  rescue
    _ -> nil
  end

  defp normalize_feature(_), do: nil

  defp expand_umbrella(features) do
    if :unstable in features do
      @granular_features ++ List.delete(features, :unstable)
    else
      features
    end
  end
end
