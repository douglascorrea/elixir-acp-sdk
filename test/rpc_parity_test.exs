defmodule ElixirAcpSdk.RpcParityTest do
  use ExUnit.Case, async: true

  alias ElixirAcpSdk.AgentSideConnection
  alias ElixirAcpSdk.ClientSideConnection
  alias ElixirAcpSdk.RpcConnection

  defmodule TestAgent do
    use ElixirAcpSdk.Agent

    @impl true
    def initialize(args) do
      {:ok, %{"protocolVersion" => Map.get(args, "protocolVersion", 1)}}
    end

    @impl true
    def authenticate(_args), do: {:ok, nil}

    @impl true
    def new_session(_args), do: {:ok, %{"sessionId" => "session-1"}}

    @impl true
    def prompt(args) do
      send(test_pid(), {:agent_prompt, args})
      {:ok, %{"stopReason" => "end_turn"}}
    end

    @impl true
    def cancel(args) do
      send(test_pid(), {:agent_cancel, args})
      :ok
    end

    @impl true
    def load_session(_args), do: {:ok, nil}

    @impl true
    def set_session_mode(args), do: {:ok, %{"mode" => args["mode"]}}

    @impl true
    def set_session_config_option(args), do: {:ok, %{"configOptions" => [args]}}

    @impl true
    def set_session_model(args), do: {:ok, %{"model" => args["model"]}}

    @impl true
    def list_sessions(_args), do: {:ok, %{"sessions" => [%{"sessionId" => "session-1"}]}}

    @impl true
    def fork_session(args), do: {:ok, %{"sessionId" => "fork-" <> args["sessionId"]}}

    @impl true
    def resume_session(args), do: {:ok, %{"sessionId" => args["sessionId"]}}

    @impl true
    def ext_method(%{"method" => method, "params" => params}) do
      {:ok, %{"method" => method, "echo" => params}}
    end

    @impl true
    def ext_notification(args) do
      send(test_pid(), {:agent_ext_notification, args})
      :ok
    end

    defp test_pid do
      Application.fetch_env!(:elixir_acp_sdk, :test_pid)
    end
  end

  defmodule SlowAgent do
    use ElixirAcpSdk.Agent

    @impl true
    def initialize(_args), do: {:ok, %{}}

    @impl true
    def authenticate(_args), do: {:ok, %{}}

    @impl true
    def new_session(_args), do: {:ok, %{"sessionId" => "slow"}}

    @impl true
    def prompt(_args) do
      Process.sleep(200)
      {:ok, %{"stopReason" => "end_turn"}}
    end

    @impl true
    def cancel(_args), do: :ok
  end

  defmodule TestClient do
    use ElixirAcpSdk.Client

    @impl true
    def request_permission(_args) do
      {:ok, %{"outcome" => %{"outcome" => "selected", "optionId" => "allow-once"}}}
    end

    @impl true
    def session_notification(args) do
      send(test_pid(), {:session_update, args})
      :ok
    end

    @impl true
    def write_text_file(_args), do: {:ok, nil}

    @impl true
    def read_text_file(args), do: {:ok, %{"content" => "read:" <> to_string(args["path"] || "")}}

    @impl true
    def create_terminal(_args), do: {:ok, %{"terminalId" => "t-1"}}

    @impl true
    def terminal_output(_args), do: {:ok, %{"output" => "ok", "exitStatus" => %{"exitCode" => 0}}}

    @impl true
    def wait_for_terminal_exit(_args), do: {:ok, %{"exitCode" => 0}}

    @impl true
    def kill_terminal_command(_args), do: {:ok, nil}

    @impl true
    def release_terminal(_args), do: {:ok, nil}

    @impl true
    def ext_method(%{"method" => method, "params" => params}) do
      {:ok, %{"method" => method, "response" => params}}
    end

    @impl true
    def ext_notification(args) do
      send(test_pid(), {:client_ext_notification, args})
      :ok
    end

    defp test_pid do
      Application.fetch_env!(:elixir_acp_sdk, :test_pid)
    end
  end

  setup do
    Application.put_env(:elixir_acp_sdk, :test_pid, self())
    :ok
  end

  test "stable roundtrip covers core methods and extension routing" do
    %{client_conn: client_conn, agent_conn: agent_conn} = start_pair(TestAgent, TestClient, [])

    assert {:ok, %{"protocolVersion" => 1}} =
             ClientSideConnection.initialize(client_conn, %{"protocolVersion" => 1})

    assert {:ok, %{}} = ClientSideConnection.authenticate(client_conn, %{"methodId" => "none"})

    assert {:ok, %{"sessionId" => "session-1"}} =
             ClientSideConnection.new_session(client_conn, %{"cwd" => "/tmp"})

    assert {:ok, %{}} =
             ClientSideConnection.load_session(client_conn, %{"sessionId" => "session-1"})

    assert {:ok, %{"mode" => "code"}} =
             ClientSideConnection.set_session_mode(client_conn, %{
               "sessionId" => "session-1",
               "mode" => "code"
             })

    assert {:ok, %{"stopReason" => "end_turn"}} =
             ClientSideConnection.prompt(client_conn, %{
               "sessionId" => "session-1",
               "prompt" => [%{"type" => "text", "text" => "hi"}]
             })

    assert_receive {:agent_prompt, %{"sessionId" => "session-1"}}

    assert :ok = ClientSideConnection.cancel(client_conn, %{"sessionId" => "session-1"})
    assert_receive {:agent_cancel, %{"sessionId" => "session-1"}}

    assert {:ok, %{"configOptions" => _}} =
             ClientSideConnection.set_session_config_option(client_conn, %{
               "sessionId" => "session-1",
               "configId" => "mode",
               "value" => "balanced"
             })

    assert {:ok, %{"outcome" => %{"optionId" => "allow-once"}}} =
             AgentSideConnection.request_permission(agent_conn, %{"sessionId" => "session-1"})

    assert {:ok, %{}} =
             AgentSideConnection.write_text_file(agent_conn, %{
               "sessionId" => "session-1",
               "path" => "a.txt",
               "content" => "x"
             })

    assert {:ok, %{"content" => "read:a.txt"}} =
             AgentSideConnection.read_text_file(agent_conn, %{
               "sessionId" => "session-1",
               "path" => "a.txt"
             })

    assert {:ok, %{"terminalId" => "t-1"}} =
             AgentSideConnection.create_terminal(agent_conn, %{
               "sessionId" => "session-1",
               "command" => "echo"
             })

    assert {:ok, %{"output" => "ok"}} =
             AgentSideConnection.terminal_output(agent_conn, %{
               "sessionId" => "session-1",
               "terminalId" => "t-1"
             })

    assert {:ok, %{"exitCode" => 0}} =
             AgentSideConnection.wait_for_terminal_exit(agent_conn, %{
               "sessionId" => "session-1",
               "terminalId" => "t-1"
             })

    assert {:ok, %{}} =
             AgentSideConnection.kill_terminal_command(agent_conn, %{
               "sessionId" => "session-1",
               "terminalId" => "t-1"
             })

    assert {:ok, %{}} =
             AgentSideConnection.release_terminal(agent_conn, %{
               "sessionId" => "session-1",
               "terminalId" => "t-1"
             })

    assert :ok =
             AgentSideConnection.session_notification(agent_conn, %{
               "sessionId" => "session-1",
               "update" => %{
                 "sessionUpdate" => "agent_message_chunk",
                 "content" => %{"type" => "text", "text" => "hello"}
               }
             })

    assert_receive {:session_update, %{"update" => %{"sessionUpdate" => "agent_message_chunk"}}}

    assert {:ok, %{"response" => %{"data" => 1}}} =
             AgentSideConnection.ext_method(agent_conn, "example.com/ping", %{"data" => 1})

    assert {:ok, %{"echo" => %{"hello" => "world"}}} =
             ClientSideConnection.ext_method(client_conn, "example.com/echo", %{
               "hello" => "world"
             })

    assert :ok = AgentSideConnection.ext_notification(agent_conn, "client/notify", %{"a" => 1})
    assert_receive {:client_ext_notification, %{"method" => "client/notify"}}

    assert :ok = ClientSideConnection.ext_notification(client_conn, "agent/notify", %{"b" => 2})
    assert_receive {:agent_ext_notification, %{"method" => "agent/notify"}}
  end

  test "unstable methods are available when features are enabled" do
    %{client_conn: client_conn, agent_conn: agent_conn} =
      start_pair(TestAgent, TestClient, [:unstable])

    assert {:ok, %{"model" => "gpt-5"}} =
             ClientSideConnection.set_session_model(client_conn, %{
               "sessionId" => "session-1",
               "model" => "gpt-5"
             })

    assert {:ok, %{"sessions" => _}} = ClientSideConnection.list_sessions(client_conn)

    assert {:ok, %{"sessionId" => "fork-session-1"}} =
             ClientSideConnection.fork_session(client_conn, %{"sessionId" => "session-1"})

    assert {:ok, %{"sessionId" => "session-1"}} =
             ClientSideConnection.resume_session(client_conn, %{"sessionId" => "session-1"})

    assert :ok =
             AgentSideConnection.session_notification(agent_conn, %{
               "sessionId" => "session-1",
               "update" => %{"sessionUpdate" => "session_info_update", "title" => "Title"}
             })

    assert :ok =
             AgentSideConnection.session_notification(agent_conn, %{
               "sessionId" => "session-1",
               "update" => %{
                 "sessionUpdate" => "usage_update",
                 "tokens" => %{"input" => 1, "output" => 2}
               }
             })

    assert_receive {:session_update, %{"update" => %{"sessionUpdate" => "session_info_update"}}}
    assert_receive {:session_update, %{"update" => %{"sessionUpdate" => "usage_update"}}}
  end

  test "unstable methods are feature-gated and return method_not_found when disabled" do
    %{client_conn: client_conn, agent_conn: agent_conn} = start_pair(TestAgent, TestClient, [])

    assert {:error, %{"code" => -32_601}} =
             ClientSideConnection.set_session_model(client_conn, %{
               "sessionId" => "session-1",
               "model" => "gpt-5"
             })

    assert {:error, %{"code" => -32_601}} = ClientSideConnection.list_sessions(client_conn)

    assert {:error, %{"code" => -32_601}} =
             ClientSideConnection.fork_session(client_conn, %{"sessionId" => "session-1"})

    assert {:error, %{"code" => -32_601}} =
             ClientSideConnection.resume_session(client_conn, %{"sessionId" => "session-1"})

    assert {:error, %{"code" => -32_601}} =
             AgentSideConnection.session_notification(agent_conn, %{
               "sessionId" => "session-1",
               "update" => %{
                 "sessionUpdate" => "usage_update",
                 "tokens" => %{"input" => 1, "output" => 2}
               }
             })
  end

  test "unknown requests return method_not_found" do
    %{client_conn: client_conn} = start_pair(TestAgent, TestClient, [])

    assert {:error, %{"code" => -32_601}} =
             RpcConnection.request(client_conn, "unknown/method", %{}, 1_000)
  end

  test "request timeout returns timeout error" do
    %{client_conn: client_conn} = start_pair(SlowAgent, TestClient, [])

    assert {:error, %{"code" => -32_002}} =
             ClientSideConnection.prompt(
               client_conn,
               %{"sessionId" => "slow", "prompt" => [%{"type" => "text", "text" => "wait"}]},
               50
             )
  end

  test "multiple concurrent in-flight requests correlate responses correctly" do
    %{agent_conn: agent_conn} = start_pair(TestAgent, TestClient, [])

    results =
      1..10
      |> Enum.map(fn i ->
        Task.async(fn ->
          AgentSideConnection.read_text_file(agent_conn, %{
            "sessionId" => "session-1",
            "path" => "file-#{i}.txt"
          })
        end)
      end)
      |> Enum.map(&Task.await(&1, 5_000))

    assert Enum.all?(results, fn
             {:ok, %{"content" => _}} -> true
             _ -> false
           end)
  end

  test "stream subscribers receive incoming and outgoing events" do
    %{client_conn: client_conn} = start_pair(TestAgent, TestClient, [])

    :ok = ClientSideConnection.subscribe(client_conn, self())

    assert {:ok, _} = ClientSideConnection.initialize(client_conn, %{"protocolVersion" => 1})

    assert_receive {:elixir_acp_stream,
                    %{direction: :outgoing, message: %{"method" => "initialize"}}}

    assert_receive {:elixir_acp_stream, %{direction: :incoming, message: %{"id" => 0}}}
  end

  defp start_pair(agent_module, client_module, features) do
    {:ok, bridge} = ElixirAcpSdk.TestBridge.start_link()

    {:ok, client_conn} =
      ClientSideConnection.start_link(
        client: client_module,
        features: features,
        transport_module: ElixirAcpSdk.TestTransport,
        transport_opts: [router: bridge]
      )

    {:ok, agent_conn} =
      AgentSideConnection.start_link(
        agent: agent_module,
        features: features,
        transport_module: ElixirAcpSdk.TestTransport,
        transport_opts: [router: bridge]
      )

    :ok = ElixirAcpSdk.TestBridge.register(bridge, :client, client_conn)
    :ok = ElixirAcpSdk.TestBridge.register(bridge, :agent, agent_conn)

    %{client_conn: client_conn, agent_conn: agent_conn, bridge: bridge}
  end
end
