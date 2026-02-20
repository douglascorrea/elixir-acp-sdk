defmodule ExampleAgent do
  use ElixirAcpSdk.Agent

  @impl true
  def initialize(args), do: {:ok, %{"protocolVersion" => Map.get(args, "protocolVersion", 1)}}

  @impl true
  def authenticate(_args), do: {:ok, %{}}

  @impl true
  def new_session(_args), do: {:ok, %{"sessionId" => "example-session"}}

  @impl true
  def prompt(_args), do: {:ok, %{"stopReason" => "end_turn"}}

  @impl true
  def cancel(_args), do: :ok
end

{:ok, conn} =
  ElixirAcpSdk.AgentSideConnection.start_link(
    agent: ExampleAgent,
    transport_opts: [command: System.find_executable("cat"), args: []]
  )

IO.puts("Agent-side connection started: #{inspect(conn)}")
Process.sleep(:infinity)
