defmodule ElixirAcpSdk.TestTransport do
  @moduledoc false

  @behaviour ElixirAcpSdk.Transport

  @impl true
  def open(opts) do
    {:ok,
     %{
       owner: Keyword.fetch!(opts, :owner),
       router: Keyword.fetch!(opts, :router)
     }}
  end

  @impl true
  def send_message(%{owner: owner, router: router} = state, payload) when is_map(payload) do
    send(router, {:test_transport_sent, owner, payload})
    {:ok, state}
  end

  @impl true
  def handle_info({:test_transport_incoming, payload}, state) when is_map(payload) do
    {:ok, [payload], state}
  end

  def handle_info(_, _), do: :unknown

  @impl true
  def close(_), do: :ok
end
