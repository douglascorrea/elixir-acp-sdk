defmodule ElixirAcpSdk.Transport do
  @moduledoc """
  Transport behaviour used by `ElixirAcpSdk.RpcConnection`.
  """

  @type transport_state :: term()

  @callback open(keyword()) :: {:ok, transport_state()} | {:error, term()}
  @callback send_message(transport_state(), map()) :: {:ok, transport_state()} | {:error, term()}

  @callback handle_info(term(), transport_state()) ::
              {:ok, [map()], transport_state()}
              | {:error, term(), transport_state()}
              | :unknown

  @callback close(transport_state()) :: :ok
end
