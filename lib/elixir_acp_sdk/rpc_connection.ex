defmodule ElixirAcpSdk.RpcConnection do
  @moduledoc """
  Bidirectional JSON-RPC connection with ACP-oriented request routing.
  """

  use GenServer

  alias ElixirAcpSdk.Errors
  alias ElixirAcpSdk.Features
  alias ElixirAcpSdk.Methods

  @default_timeout 120_000

  @type error_map :: %{required(String.t()) => term()}

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts)

  @spec request(pid(), String.t(), map(), pos_integer()) :: {:ok, term()} | {:error, error_map()}
  def request(conn_pid, method, params \\ %{}, timeout_ms \\ @default_timeout)
      when is_pid(conn_pid) and is_binary(method) and is_integer(timeout_ms) and timeout_ms > 0 do
    GenServer.call(conn_pid, {:request, method, params, timeout_ms}, timeout_ms + 1_000)
  catch
    :exit, reason ->
      {:error, Errors.internal_error(%{reason: inspect(reason)})}
  end

  @spec notify(pid(), String.t(), map()) :: :ok | {:error, error_map()}
  def notify(conn_pid, method, params \\ %{})
      when is_pid(conn_pid) and is_binary(method) do
    GenServer.call(conn_pid, {:notify, method, params})
  catch
    :exit, reason ->
      {:error, Errors.internal_error(%{reason: inspect(reason)})}
  end

  @spec subscribe(pid(), pid()) :: :ok
  def subscribe(conn_pid, subscriber \\ self()) when is_pid(conn_pid) and is_pid(subscriber) do
    GenServer.call(conn_pid, {:subscribe, subscriber})
  end

  @spec unsubscribe(pid(), pid()) :: :ok
  def unsubscribe(conn_pid, subscriber \\ self()) when is_pid(conn_pid) and is_pid(subscriber) do
    GenServer.call(conn_pid, {:unsubscribe, subscriber})
  end

  @spec features(pid()) :: [Features.feature()]
  def features(conn_pid) when is_pid(conn_pid) do
    GenServer.call(conn_pid, :features)
  end

  @impl true
  def init(opts) do
    handler_module = Keyword.fetch!(opts, :handler_module)
    handler_args = Keyword.get(opts, :handler_args, [])

    transport_module =
      Keyword.get(opts, :transport_module, ElixirAcpSdk.Transport.Ndjson)

    transport_opts = Keyword.get(opts, :transport_opts, [])

    features =
      opts
      |> Keyword.get(:features, [])
      |> Features.normalize()

    with {:ok, handler_state} <- handler_module.init(handler_args),
         {:ok, transport_state} <-
           transport_module.open(Keyword.put(transport_opts, :owner, self())) do
      {:ok,
       %{
         handler_module: handler_module,
         handler_state: handler_state,
         transport_module: transport_module,
         transport_state: transport_state,
         pending: %{},
         next_id: 0,
         subscribers: MapSet.new(),
         features: features,
         cancelled_requests: MapSet.new(),
         closed_reason: nil
       }}
    else
      {:error, reason} -> {:stop, reason}
    end
  end

  @impl true
  def handle_call(:features, _from, state), do: {:reply, state.features, state}

  def handle_call({:subscribe, pid}, _from, state) do
    {:reply, :ok, %{state | subscribers: MapSet.put(state.subscribers, pid)}}
  end

  def handle_call({:unsubscribe, pid}, _from, state) do
    {:reply, :ok, %{state | subscribers: MapSet.delete(state.subscribers, pid)}}
  end

  def handle_call({:request, method, params, timeout_ms}, from, state) do
    id = state.next_id

    payload = %{
      "jsonrpc" => "2.0",
      "id" => id,
      "method" => method,
      "params" => normalize_params(params)
    }

    case send_outgoing(payload, state) do
      {:ok, state} ->
        timer_ref = Process.send_after(self(), {:request_timeout, id}, timeout_ms)
        pending = Map.put(state.pending, id, %{from: from, timer_ref: timer_ref})
        {:noreply, %{state | next_id: id + 1, pending: pending}}

      {:error, reason, state} ->
        {:reply, {:error, Errors.internal_error(%{reason: inspect(reason)})}, state}
    end
  end

  def handle_call({:notify, method, params}, _from, state) do
    payload = %{
      "jsonrpc" => "2.0",
      "method" => method,
      "params" => normalize_params(params)
    }

    case send_outgoing(payload, state) do
      {:ok, state} ->
        {:reply, :ok, state}

      {:error, reason, state} ->
        {:reply, {:error, Errors.internal_error(%{reason: inspect(reason)})}, state}
    end
  end

  @impl true
  def handle_info({:request_timeout, id}, state) do
    case Map.pop(state.pending, id) do
      {nil, pending} ->
        {:noreply, %{state | pending: pending}}

      {%{from: from}, pending} ->
        GenServer.reply(
          from,
          {:error, Errors.error(-32_002, "Request timed out", %{request_id: id})}
        )

        {:noreply, %{state | pending: pending}}
    end
  end

  def handle_info(message, state) do
    case state.transport_module.handle_info(message, state.transport_state) do
      {:ok, incoming_messages, transport_state} ->
        next_state =
          incoming_messages
          |> Enum.reduce(%{state | transport_state: transport_state}, &handle_incoming_message/2)

        {:noreply, next_state}

      {:error, reason, transport_state} ->
        {:stop, reason, drain_pending(%{state | transport_state: transport_state}, reason)}

      :unknown ->
        delegate_handler_info(message, state)
    end
  end

  @impl true
  def terminate(reason, state) do
    _ = drain_pending(state, reason)
    _ = state.transport_module.close(state.transport_state)
    :ok
  rescue
    _ -> :ok
  end

  defp handle_incoming_message(%{"id" => id, "method" => method} = payload, state)
       when is_binary(method) do
    state
    |> broadcast(:incoming, payload)
    |> handle_incoming_request(id, method, Map.get(payload, "params", %{}))
  end

  defp handle_incoming_message(%{"id" => id} = payload, state) do
    state
    |> broadcast(:incoming, payload)
    |> handle_incoming_response(id, payload)
  end

  defp handle_incoming_message(%{"method" => method} = payload, state) when is_binary(method) do
    state
    |> broadcast(:incoming, payload)
    |> handle_incoming_notification(method, Map.get(payload, "params", %{}))
  end

  defp handle_incoming_message(_payload, state), do: state

  defp handle_incoming_response(state, id, payload) do
    case Map.pop(state.pending, id) do
      {nil, pending} ->
        %{state | pending: pending}

      {%{from: from, timer_ref: timer_ref}, pending} ->
        _ = Process.cancel_timer(timer_ref)

        cond do
          Map.has_key?(payload, "result") ->
            GenServer.reply(from, {:ok, Map.get(payload, "result")})

          Map.has_key?(payload, "error") ->
            GenServer.reply(from, {:error, Errors.normalize(Map.get(payload, "error"))})

          true ->
            GenServer.reply(from, {:ok, nil})
        end

        %{state | pending: pending}
    end
  end

  defp handle_incoming_request(state, id, method, params) do
    if MapSet.member?(state.cancelled_requests, id) do
      cancelled_requests = MapSet.delete(state.cancelled_requests, id)

      state
      |> Map.put(:cancelled_requests, cancelled_requests)
      |> send_response(id, {:error, request_cancelled_error(state.features)})
    else
      {result, handler_state} =
        invoke_request_handler(state.handler_module, method, params, state.handler_state)

      state = %{state | handler_state: handler_state}

      case result do
        :noreply -> state
        {:ok, response} -> send_response(state, id, {:ok, response})
        {:error, error} -> send_response(state, id, {:error, error})
      end
    end
  end

  defp handle_incoming_notification(state, method, params) do
    is_cancel_request =
      method == Methods.unstable_protocol_method(:cancel_request) and
        Features.enabled?(state.features, :unstable_cancel_request)

    if is_cancel_request do
      request_id = Map.get(params, "id")
      %{state | cancelled_requests: MapSet.put(state.cancelled_requests, request_id)}
    else
      {_result, handler_state} =
        invoke_notification_handler(state.handler_module, method, params, state.handler_state)

      %{state | handler_state: handler_state}
    end
  end

  defp invoke_request_handler(handler_module, method, params, handler_state) do
    case handler_module.handle_request(method, normalize_params(params), handler_state) do
      {:ok, result, new_handler_state} ->
        {{:ok, result}, new_handler_state}

      {:error, error, new_handler_state} ->
        {{:error, Errors.normalize(error)}, new_handler_state}

      {:noreply, new_handler_state} ->
        {:noreply, new_handler_state}

      other ->
        {{:error, Errors.internal_error(%{reason: inspect(other)})}, handler_state}
    end
  rescue
    error ->
      {{:error, Errors.internal_error(%{reason: Exception.message(error)})}, handler_state}
  end

  defp invoke_notification_handler(handler_module, method, params, handler_state) do
    case handler_module.handle_notification(method, normalize_params(params), handler_state) do
      {:ok, new_handler_state} ->
        {:ok, new_handler_state}

      {:error, _error, new_handler_state} ->
        {:error, new_handler_state}

      other ->
        {{:error, Errors.internal_error(%{reason: inspect(other)})}, handler_state}
    end
  rescue
    _ -> {:error, handler_state}
  end

  defp send_response(state, id, {:ok, result}) do
    payload = %{"jsonrpc" => "2.0", "id" => id, "result" => result}

    case send_outgoing(payload, state) do
      {:ok, state} -> state
      {:error, _reason, state} -> state
    end
  end

  defp send_response(state, id, {:error, error}) do
    payload = %{"jsonrpc" => "2.0", "id" => id, "error" => Errors.normalize(error)}

    case send_outgoing(payload, state) do
      {:ok, state} -> state
      {:error, _reason, state} -> state
    end
  end

  defp send_outgoing(payload, state) do
    case state.transport_module.send_message(state.transport_state, payload) do
      {:ok, transport_state} ->
        {:ok,
         state |> Map.put(:transport_state, transport_state) |> broadcast(:outgoing, payload)}

      {:error, reason} ->
        {:error, reason, state}
    end
  end

  defp normalize_params(params) when is_map(params), do: params
  defp normalize_params(nil), do: %{}

  defp normalize_params(params) do
    case params do
      list when is_list(list) -> %{"items" => list}
      _ -> %{"value" => params}
    end
  end

  defp request_cancelled_error(features) do
    if Features.enabled?(features, :unstable_cancel_request) do
      Errors.request_cancelled()
    else
      Errors.internal_error(%{reason: "request cancelled"})
    end
  end

  defp delegate_handler_info(message, state) do
    handler_module = state.handler_module

    if function_exported?(handler_module, :handle_info, 2) do
      case handler_module.handle_info(message, state.handler_state) do
        {:noreply, handler_state} ->
          {:noreply, %{state | handler_state: handler_state}}

        {:stop, reason, handler_state} ->
          {:stop, reason, %{state | handler_state: handler_state}}

        _ ->
          {:noreply, state}
      end
    else
      {:noreply, state}
    end
  end

  defp broadcast(state, direction, payload) do
    event = %{
      direction: direction,
      message: payload,
      at: System.system_time(:millisecond)
    }

    Enum.each(state.subscribers, fn pid ->
      send(pid, {:elixir_acp_stream, event})
    end)

    state
  end

  defp drain_pending(state, reason) do
    Enum.each(state.pending, fn {id, %{from: from, timer_ref: timer_ref}} ->
      _ = Process.cancel_timer(timer_ref)

      GenServer.reply(
        from,
        {:error, Errors.internal_error(%{reason: inspect(reason), request_id: id})}
      )
    end)

    %{state | pending: %{}, closed_reason: reason}
  end
end
