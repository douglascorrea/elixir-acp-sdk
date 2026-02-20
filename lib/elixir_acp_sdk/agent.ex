defmodule ElixirAcpSdk.Agent do
  @moduledoc """
  Behaviour for ACP agent implementations (client->agent requests).

  Optional methods default to `method_not_found` for Rust SDK parity.
  """

  alias ElixirAcpSdk.Errors

  @type callback_result :: {:ok, term()} | {:error, map()}

  @callback initialize(map()) :: callback_result()
  @callback authenticate(map()) :: callback_result()
  @callback new_session(map()) :: callback_result()
  @callback prompt(map()) :: callback_result()
  @callback cancel(map()) :: {:ok, term()} | :ok | {:error, map()}

  @callback load_session(map()) :: callback_result()
  @callback set_session_mode(map()) :: callback_result()
  @callback set_session_config_option(map()) :: callback_result()

  @callback set_session_model(map()) :: callback_result()
  @callback list_sessions(map()) :: callback_result()
  @callback fork_session(map()) :: callback_result()
  @callback resume_session(map()) :: callback_result()

  @callback ext_method(map()) :: callback_result()
  @callback ext_notification(map()) :: {:ok, term()} | :ok | {:error, map()}

  defmacro __using__(_opts) do
    quote do
      @behaviour ElixirAcpSdk.Agent

      @impl true
      def load_session(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def set_session_mode(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def set_session_config_option(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def set_session_model(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def list_sessions(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def fork_session(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def resume_session(_args), do: {:error, Errors.method_not_found()}

      @impl true
      def ext_method(_args), do: {:ok, nil}

      @impl true
      def ext_notification(_args), do: :ok

      defoverridable load_session: 1,
                     set_session_mode: 1,
                     set_session_config_option: 1,
                     set_session_model: 1,
                     list_sessions: 1,
                     fork_session: 1,
                     resume_session: 1,
                     ext_method: 1,
                     ext_notification: 1
    end
  end
end
