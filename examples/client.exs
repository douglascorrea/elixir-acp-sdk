defmodule ExampleClient do
  use ElixirAcpSdk.Client

  @impl true
  def request_permission(_args), do: {:ok, %{"outcome" => %{"outcome" => "cancelled"}}}

  @impl true
  def session_notification(args) do
    IO.inspect(args, label: "session/update")
    :ok
  end
end

{:ok, conn} =
  ElixirAcpSdk.ClientSideConnection.start_link(
    client: ExampleClient,
    transport_opts: [command: System.find_executable("cat"), args: []]
  )

IO.puts("Client-side connection started: #{inspect(conn)}")
Process.sleep(:infinity)
