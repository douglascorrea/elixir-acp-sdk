defmodule ElixirAcpSdk.ClientSideConnection do
  @moduledoc """
  Client-side ACP connection.

  Outgoing methods call the agent (`initialize`, `session/new`, `session/prompt`, ...).
  Incoming methods dispatch agent->client requests/notifications to the configured
  `ElixirAcpSdk.Client` implementation.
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
      handler_args: [client: Keyword.fetch!(opts, :client), features: features],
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

  @spec initialize(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def initialize(conn_pid, args, timeout_ms \\ @default_timeout),
    do:
      RpcConnection.request(conn_pid, Methods.stable_agent_method(:initialize), args, timeout_ms)

  @spec authenticate(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def authenticate(conn_pid, args, timeout_ms \\ @default_timeout) do
    conn_pid
    |> RpcConnection.request(Methods.stable_agent_method(:authenticate), args, timeout_ms)
    |> normalize_optional_response()
  end

  @spec new_session(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def new_session(conn_pid, args, timeout_ms \\ @default_timeout),
    do:
      RpcConnection.request(conn_pid, Methods.stable_agent_method(:session_new), args, timeout_ms)

  @spec load_session(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def load_session(conn_pid, args, timeout_ms \\ @default_timeout) do
    conn_pid
    |> RpcConnection.request(Methods.stable_agent_method(:session_load), args, timeout_ms)
    |> normalize_optional_response()
  end

  @spec set_session_mode(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def set_session_mode(conn_pid, args, timeout_ms \\ @default_timeout),
    do:
      RpcConnection.request(
        conn_pid,
        Methods.stable_agent_method(:session_set_mode),
        args,
        timeout_ms
      )

  @spec prompt(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def prompt(conn_pid, args, timeout_ms \\ @default_timeout),
    do:
      RpcConnection.request(
        conn_pid,
        Methods.stable_agent_method(:session_prompt),
        args,
        timeout_ms
      )

  @spec cancel(pid(), map()) :: :ok | {:error, map()}
  def cancel(conn_pid, args),
    do: RpcConnection.notify(conn_pid, Methods.stable_agent_method(:session_cancel), args)

  @spec set_session_config_option(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def set_session_config_option(conn_pid, args, timeout_ms \\ @default_timeout),
    do:
      RpcConnection.request(
        conn_pid,
        Methods.stable_agent_method(:session_set_config_option),
        args,
        timeout_ms
      )

  @spec set_session_model(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def set_session_model(conn_pid, args, timeout_ms \\ @default_timeout) do
    with :ok <- ensure_feature_enabled(conn_pid, :unstable_session_model) do
      RpcConnection.request(
        conn_pid,
        Methods.unstable_agent_method(:session_set_model),
        args,
        timeout_ms
      )
    end
  end

  @spec list_sessions(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def list_sessions(conn_pid, args \\ %{}, timeout_ms \\ @default_timeout) do
    with :ok <- ensure_feature_enabled(conn_pid, :unstable_session_list) do
      RpcConnection.request(
        conn_pid,
        Methods.unstable_agent_method(:session_list),
        args,
        timeout_ms
      )
    end
  end

  @spec fork_session(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def fork_session(conn_pid, args, timeout_ms \\ @default_timeout) do
    with :ok <- ensure_feature_enabled(conn_pid, :unstable_session_fork) do
      RpcConnection.request(
        conn_pid,
        Methods.unstable_agent_method(:session_fork),
        args,
        timeout_ms
      )
    end
  end

  @spec resume_session(pid(), map(), pos_integer()) :: {:ok, term()} | {:error, map()}
  def resume_session(conn_pid, args, timeout_ms \\ @default_timeout) do
    with :ok <- ensure_feature_enabled(conn_pid, :unstable_session_resume) do
      RpcConnection.request(
        conn_pid,
        Methods.unstable_agent_method(:session_resume),
        args,
        timeout_ms
      )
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
       client: Keyword.fetch!(args, :client),
       features: Keyword.get(args, :features, [])
     }}
  end

  @impl true
  def handle_request(method, params, state) do
    case Methods.stable_client_method_name(method) do
      :session_request_permission ->
        call_request(state.client, :request_permission, params, state)

      :fs_write_text_file ->
        call_request(state.client, :write_text_file, params, state)

      :fs_read_text_file ->
        call_request(state.client, :read_text_file, params, state)

      :terminal_create ->
        call_request(state.client, :create_terminal, params, state)

      :terminal_output ->
        call_request(state.client, :terminal_output, params, state)

      :terminal_wait_for_exit ->
        call_request(state.client, :wait_for_terminal_exit, params, state)

      :terminal_kill ->
        call_request(state.client, :kill_terminal_command, params, state)

      :terminal_release ->
        call_request(state.client, :release_terminal, params, state)

      _ ->
        handle_extension_request(method, params, state)
    end
  end

  @impl true
  def handle_notification(method, params, state) do
    case Methods.stable_client_method_name(method) do
      :session_update ->
        if allowed_session_update?(params, state.features) do
          call_notification(state.client, :session_notification, params, state)
        else
          {:ok, state}
        end

      _ ->
        handle_extension_notification(method, params, state)
    end
  end

  defp handle_extension_request("_" <> ext_method, params, state) do
    payload = %{"method" => ext_method, "params" => params}
    call_request(state.client, :ext_method, payload, state)
  end

  defp handle_extension_request(_method, _params, state) do
    {:error, Errors.method_not_found(), state}
  end

  defp handle_extension_notification("_" <> ext_method, params, state) do
    payload = %{"method" => ext_method, "params" => params}
    call_notification(state.client, :ext_notification, payload, state)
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

  defp ensure_feature_enabled(conn_pid, feature) do
    if Features.enabled?(RpcConnection.features(conn_pid), feature) do
      :ok
    else
      {:error, Errors.method_not_found()}
    end
  end

  defp normalize_optional_response({:ok, nil}), do: {:ok, %{}}
  defp normalize_optional_response(other), do: other
end
