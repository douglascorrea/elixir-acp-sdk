defmodule ElixirAcpSdk.TestBridge do
  @moduledoc false

  def start_link do
    pid = spawn_link(fn -> loop(%{}) end)
    {:ok, pid}
  end

  def register(bridge, role, connection_pid)
      when is_pid(bridge) and role in [:client, :agent] and is_pid(connection_pid) do
    send(bridge, {:register, role, connection_pid})
    :ok
  end

  defp loop(state) do
    receive do
      {:register, role, connection_pid} ->
        loop(Map.put(state, role, connection_pid))

      {:test_transport_sent, from, payload} ->
        maybe_forward(state, from, payload)
        loop(state)

      _ ->
        loop(state)
    end
  end

  defp maybe_forward(state, from, payload) do
    peer =
      cond do
        from == Map.get(state, :client) -> Map.get(state, :agent)
        from == Map.get(state, :agent) -> Map.get(state, :client)
        true -> nil
      end

    if is_pid(peer) and is_map(payload) do
      send(peer, {:test_transport_incoming, payload})
    end
  end
end
