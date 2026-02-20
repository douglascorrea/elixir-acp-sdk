defmodule ElixirAcpSdk.Client do
  @moduledoc """
  Behaviour for ACP client implementations (agent->client requests).

  Optional methods default to `method_not_found` for Rust SDK parity.
  """

  alias ElixirAcpSdk.Errors

  @type callback_result :: {:ok, term()} | {:error, map()}

  @callback request_permission(map()) :: callback_result()
  @callback session_notification(map()) :: :ok | {:ok, term()} | {:error, map()}

  @callback write_text_file(map()) :: callback_result()
  @callback read_text_file(map()) :: callback_result()
  @callback create_terminal(map()) :: callback_result()
  @callback terminal_output(map()) :: callback_result()
  @callback wait_for_terminal_exit(map()) :: callback_result()
  @callback kill_terminal_command(map()) :: callback_result()
  @callback release_terminal(map()) :: callback_result()

  @callback ext_method(map()) :: callback_result()
  @callback ext_notification(map()) :: :ok | {:ok, term()} | {:error, map()}

  defmacro __using__(_opts) do
    quote do
      @behaviour ElixirAcpSdk.Client

      @impl true
      def write_text_file(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def read_text_file(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def create_terminal(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def terminal_output(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def wait_for_terminal_exit(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def kill_terminal_command(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def release_terminal(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def ext_method(_args), do: {:ok, nil}

      @impl true
      def ext_notification(_args), do: :ok

      defoverridable write_text_file: 1,
                     read_text_file: 1,
                     create_terminal: 1,
                     terminal_output: 1,
                     wait_for_terminal_exit: 1,
                     kill_terminal_command: 1,
                     release_terminal: 1,
                     ext_method: 1,
                     ext_notification: 1
    end
  end
end
