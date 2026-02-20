defmodule ElixirAcpSdk.Methods do
  @moduledoc """
  ACP method name constants loaded from official `meta.json` snapshots.
  """

  @meta_path Path.expand("../../priv/schema/meta.json", __DIR__)
  @meta_unstable_path Path.expand("../../priv/schema/meta.unstable.json", __DIR__)

  @external_resource @meta_path
  @external_resource @meta_unstable_path

  @stable_meta @meta_path |> File.read!() |> Jason.decode!()
  @unstable_meta @meta_unstable_path |> File.read!() |> Jason.decode!()

  @stable_agent_methods Map.new(@stable_meta["agentMethods"], fn {k, v} ->
                          {String.to_atom(k), v}
                        end)
  @stable_client_methods Map.new(@stable_meta["clientMethods"], fn {k, v} ->
                           {String.to_atom(k), v}
                         end)

  @unstable_agent_methods Map.new(@unstable_meta["agentMethods"], fn {k, v} ->
                            {String.to_atom(k), v}
                          end)
  @unstable_client_methods Map.new(@unstable_meta["clientMethods"], fn {k, v} ->
                             {String.to_atom(k), v}
                           end)
  @unstable_protocol_methods Map.new(@unstable_meta["protocolMethods"] || %{}, fn {k, v} ->
                               {String.to_atom(k), v}
                             end)

  @stable_agent_methods_by_value Map.new(@stable_agent_methods, fn {k, v} -> {v, k} end)
  @stable_client_methods_by_value Map.new(@stable_client_methods, fn {k, v} -> {v, k} end)

  @unstable_agent_methods_by_value Map.new(@unstable_agent_methods, fn {k, v} -> {v, k} end)
  @unstable_client_methods_by_value Map.new(@unstable_client_methods, fn {k, v} -> {v, k} end)
  @unstable_protocol_methods_by_value Map.new(@unstable_protocol_methods, fn {k, v} -> {v, k} end)

  @spec stable_agent_methods() :: %{atom() => String.t()}
  def stable_agent_methods, do: @stable_agent_methods

  @spec stable_client_methods() :: %{atom() => String.t()}
  def stable_client_methods, do: @stable_client_methods

  @spec unstable_agent_methods() :: %{atom() => String.t()}
  def unstable_agent_methods, do: @unstable_agent_methods

  @spec unstable_client_methods() :: %{atom() => String.t()}
  def unstable_client_methods, do: @unstable_client_methods

  @spec unstable_protocol_methods() :: %{atom() => String.t()}
  def unstable_protocol_methods, do: @unstable_protocol_methods

  @spec stable_agent_method(atom()) :: String.t()
  def stable_agent_method(name), do: Map.fetch!(@stable_agent_methods, name)

  @spec stable_client_method(atom()) :: String.t()
  def stable_client_method(name), do: Map.fetch!(@stable_client_methods, name)

  @spec unstable_agent_method(atom()) :: String.t()
  def unstable_agent_method(name), do: Map.fetch!(@unstable_agent_methods, name)

  @spec unstable_client_method(atom()) :: String.t()
  def unstable_client_method(name), do: Map.fetch!(@unstable_client_methods, name)

  @spec unstable_protocol_method(atom()) :: String.t()
  def unstable_protocol_method(name), do: Map.fetch!(@unstable_protocol_methods, name)

  @spec stable_agent_method_name(String.t()) :: atom() | nil
  def stable_agent_method_name(method), do: Map.get(@stable_agent_methods_by_value, method)

  @spec stable_client_method_name(String.t()) :: atom() | nil
  def stable_client_method_name(method), do: Map.get(@stable_client_methods_by_value, method)

  @spec unstable_agent_method_name(String.t()) :: atom() | nil
  def unstable_agent_method_name(method), do: Map.get(@unstable_agent_methods_by_value, method)

  @spec unstable_client_method_name(String.t()) :: atom() | nil
  def unstable_client_method_name(method), do: Map.get(@unstable_client_methods_by_value, method)

  @spec unstable_protocol_method_name(String.t()) :: atom() | nil
  def unstable_protocol_method_name(method),
    do: Map.get(@unstable_protocol_methods_by_value, method)
end
