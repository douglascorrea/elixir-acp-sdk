defmodule ElixirAcpSdk.AgentSideConnection do
  @moduledoc """
  Agent-side ACP connection.

  Outgoing methods call the client (`session/request_permission`, `fs/*`, `terminal/*`, ...).
  Incoming methods dispatch client->agent requests/notifications to the configured
  `ElixirAcpSdk.Agent` implementation.
  """

  @behaviour ElixirAcpSdk.ConnectionHandler

  alias ElixirAcpSdk.Errors
  alias ElixirAcpSdk.Features
  alias ElixirAcpSdk.Methods
  alias ElixirAcpSdk.RpcConnection

  @default_timeout 120_000

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    features = opts |> Keyword.get(:features, []) |> Features.normalize()

    RpcConnection.start_link(
      handler_module: __MODULE__,
      handler_args: [agent: Keyword.fetch!(opts, :agent), features: features],
      transport_module: Keyword.get(opts, :transport_module, ElixirAcpSdk.Transport.Ndjson),
      transport_opts: Keyword.get(opts, :transport_opts, []),
      features: features
    )
  end

  @spec subscribe(pid(), pid()) :: :ok
  def subscribe(conn_pid, subscriber \\ self()), do: RpcConnection.subscribe(conn_pid, subscriber)

  @spec unsubscribe(pid(), pid()) :: :ok
  def unsubscribe(conn_pid, subscriber \\ self()),
    do: RpcConnection.unsubscribe(conn_pid, subscriber)

  @spec features(pid()) :: [Features.feature()]
  def features(conn_pid), do: RpcConnection.features(conn_pid)

  @spec request_permission(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def request_permission(conn_pid, args, timeout_ms \\ @default_timeout),
    do:
      RpcConnection.request(
        conn_pid,
        Methods.stable_client_method(:session_request_permission),
        args,
        timeout_ms
      )

  @spec write_text_file(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def write_text_file(conn_pid, args, timeout_ms \\ @default_timeout) do
    conn_pid
    |> RpcConnection.request(Methods.stable_client_method(:fs_write_text_file), args, timeout_ms)
    |> normalize_optional_response()
  end

  @spec read_text_file(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def read_text_file(conn_pid, args, timeout_ms \\ @default_timeout),
    do:
      RpcConnection.request(
        conn_pid,
        Methods.stable_client_method(:fs_read_text_file),
        args,
        timeout_ms
      )

  @spec create_terminal(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def create_terminal(conn_pid, args, timeout_ms \\ @default_timeout),
    do:
      RpcConnection.request(
        conn_pid,
        Methods.stable_client_method(:terminal_create),
        args,
        timeout_ms
      )

  @spec terminal_output(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def terminal_output(conn_pid, args, timeout_ms \\ @default_timeout),
    do:
      RpcConnection.request(
        conn_pid,
        Methods.stable_client_method(:terminal_output),
        args,
        timeout_ms
      )

  @spec wait_for_terminal_exit(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def wait_for_terminal_exit(conn_pid, args, timeout_ms \\ @default_timeout),
    do:
      RpcConnection.request(
        conn_pid,
        Methods.stable_client_method(:terminal_wait_for_exit),
        args,
        timeout_ms
      )

  @spec kill_terminal_command(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def kill_terminal_command(conn_pid, args, timeout_ms \\ @default_timeout) do
    conn_pid
    |> RpcConnection.request(Methods.stable_client_method(:terminal_kill), args, timeout_ms)
    |> normalize_optional_response()
  end

  @spec release_terminal(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def release_terminal(conn_pid, args, timeout_ms \\ @default_timeout) do
    conn_pid
    |> RpcConnection.request(Methods.stable_client_method(:terminal_release), args, timeout_ms)
    |> normalize_optional_response()
  end

  @spec session_notification(pid(), map()) :: :ok | {:error, map()}
  def session_notification(conn_pid, args) do
    if allowed_session_update?(args, RpcConnection.features(conn_pid)) do
      RpcConnection.notify(conn_pid, Methods.stable_client_method(:session_update), args)
    else
      {:error, Errors.method_not_found()}
    end
  end

  @spec ext_method(pid(), String.t(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def ext_method(conn_pid, method, params, timeout_ms \\ @default_timeout)
      when is_binary(method) do
    RpcConnection.request(conn_pid, "_" <> method, params, timeout_ms)
  end

  @spec ext_notification(pid(), String.t(), map()) :: :ok | {:error, map()}
  def ext_notification(conn_pid, method, params) when is_binary(method) do
    RpcConnection.notify(conn_pid, "_" <> method, params)
  end

  @impl true
  def init(args) do
    {:ok,
     %{
       agent: Keyword.fetch!(args, :agent),
       features: Keyword.get(args, :features, [])
     }}
  end

  @impl true
  def handle_request(method, params, state) do
    stable_request = Methods.stable_agent_method_name(method)
    unstable_request = Methods.unstable_agent_method_name(method)

    case {stable_request, unstable_request} do
      {:initialize, _} ->
        call_request(state.agent, :initialize, params, state)

      {:authenticate, _} ->
        call_request(state.agent, :authenticate, params, state)

      {:session_new, _} ->
        call_request(state.agent, :new_session, params, state)

      {:session_load, _} ->
        call_request(state.agent, :load_session, params, state)

      {:session_set_mode, _} ->
        call_request(state.agent, :set_session_mode, params, state)

      {:session_prompt, _} ->
        call_request(state.agent, :prompt, params, state)

      {:session_set_config_option, _} ->
        call_request(state.agent, :set_session_config_option, params, state)

      {_, :session_set_model} ->
        call_unstable_request(
          state.agent,
          :set_session_model,
          :unstable_session_model,
          params,
          state
        )

      {_, :session_list} ->
        call_unstable_request(state.agent, :list_sessions, :unstable_session_list, params, state)

      {_, :session_fork} ->
        call_unstable_request(state.agent, :fork_session, :unstable_session_fork, params, state)

      {_, :session_resume} ->
        call_unstable_request(
          state.agent,
          :resume_session,
          :unstable_session_resume,
          params,
          state
        )

      _ ->
        handle_extension_request(method, params, state)
    end
  end

  @impl true
  def handle_notification(method, params, state) do
    case Methods.stable_agent_method_name(method) do
      :session_cancel -> call_notification(state.agent, :cancel, params, state)
      _ -> handle_extension_notification(method, params, state)
    end
  end

  defp call_unstable_request(agent_module, callback, feature, params, state) do
    if Features.enabled?(state.features, feature) do
      call_request(agent_module, callback, params, state)
    else
      {:error, Errors.method_not_found(), state}
    end
  end

  defp handle_extension_request("_" <> ext_method, params, state) do
    payload = %{"method" => ext_method, "params" => params}
    call_request(state.agent, :ext_method, payload, state)
  end

  defp handle_extension_request(_method, _params, state) do
    {:error, Errors.method_not_found(), state}
  end

  defp handle_extension_notification("_" <> ext_method, params, state) do
    payload = %{"method" => ext_method, "params" => params}
    call_notification(state.agent, :ext_notification, payload, state)
  end

  defp handle_extension_notification(_method, _params, state), do: {:ok, state}

  defp call_request(module, function_name, params, state) do
    result =
      try do
        apply(module, function_name, [params])
      rescue
        error -> {:error, Errors.internal_error(%{reason: Exception.message(error)})}
      end

    case result do
      {:ok, response} -> {:ok, response, state}
      {:error, error} -> {:error, Errors.normalize(error), state}
      other -> {:error, Errors.internal_error(%{reason: inspect(other)}), state}
    end
  end

  defp call_notification(module, function_name, params, state) do
    result =
      try do
        apply(module, function_name, [params])
      rescue
        error -> {:error, Errors.internal_error(%{reason: Exception.message(error)})}
      end

    case result do
      :ok -> {:ok, state}
      {:ok, _} -> {:ok, state}
      {:error, error} -> {:error, Errors.normalize(error), state}
      _ -> {:ok, state}
    end
  end

  defp allowed_session_update?(params, features) do
    update_type =
      params
      |> Map.get("update", %{})
      |> case do
        update when is_map(update) ->
          Map.get(update, "sessionUpdate") ||
            Map.get(update, "session_update") ||
            Map.get(update, "type")

        _ ->
          nil
      end

    case Features.requires_unstable_update?(update_type || "") do
      nil -> true
      feature -> Features.enabled?(features, feature)
    end
  end

  defp normalize_optional_response({:ok, nil}), do: {:ok, %{}}
  defp normalize_optional_response(other), do: other
end
