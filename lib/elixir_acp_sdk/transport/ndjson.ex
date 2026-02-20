defmodule ElixirAcpSdk.Transport.Ndjson do
  @moduledoc """
  NDJSON transport over an external process port.
  """

  @behaviour ElixirAcpSdk.Transport

  @impl true
  def open(opts) do
    command = Keyword.fetch!(opts, :command)
    args = Keyword.get(opts, :args, [])

    port_opts = [
      :binary,
      :exit_status,
      :hide,
      :stderr_to_stdout,
      :use_stdio,
      args: Enum.map(args, &to_string/1)
    ]

    try do
      port = Port.open({:spawn_executable, command}, port_opts)
      {:ok, %{port: port, buffer: ""}}
    rescue
      error ->
        {:error, {:failed_to_open_port, Exception.message(error)}}
    end
  end

  @impl true
  def send_message(%{port: port} = state, payload) when is_map(payload) do
    with {:ok, json} <- Jason.encode(payload),
         true <- Port.command(port, json <> "\n") do
      {:ok, state}
    else
      {:error, reason} -> {:error, {:encode_failed, reason}}
      false -> {:error, :port_command_failed}
    end
  end

  @impl true
  def handle_info({port, {:data, data}}, %{port: port, buffer: buffer} = state)
      when is_binary(data) do
    {messages, new_buffer} = decode_lines(buffer, data)
    {:ok, messages, %{state | buffer: new_buffer}}
  end

  def handle_info({port, {:exit_status, status}}, %{port: port} = state) do
    {:error, {:port_exit_status, status}, state}
  end

  def handle_info(_, _), do: :unknown

  @impl true
  def close(%{port: port}) when is_port(port) do
    Port.close(port)
    :ok
  rescue
    _ -> :ok
  end

  def close(_), do: :ok

  @spec decode_lines(String.t(), binary()) :: {[map()], String.t()}
  def decode_lines(buffer, data) do
    text = buffer <> data

    case String.split(text, "\n") do
      [] ->
        {[], ""}

      [single] ->
        {[], single}

      parts ->
        {lines, [tail]} = Enum.split(parts, -1)

        messages =
          lines
          |> Enum.reject(&(&1 == ""))
          |> Enum.flat_map(fn line ->
            case Jason.decode(line) do
              {:ok, decoded} when is_map(decoded) -> [decoded]
              _ -> []
            end
          end)

        {messages, tail}
    end
  end
end
