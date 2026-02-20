defmodule ElixirAcpSdk.MethodsTest do
  use ExUnit.Case, async: true

  alias ElixirAcpSdk.Methods

  test "contains stable method constants from official meta" do
    assert Methods.stable_agent_method(:initialize) == "initialize"
    assert Methods.stable_agent_method(:session_prompt) == "session/prompt"
    assert Methods.stable_client_method(:session_update) == "session/update"
    assert Methods.stable_client_method(:terminal_create) == "terminal/create"
  end

  test "contains unstable method constants from official meta.unstable" do
    assert Methods.unstable_agent_method(:session_set_model) == "session/set_model"
    assert Methods.unstable_agent_method(:session_list) == "session/list"
    assert Methods.unstable_agent_method(:session_fork) == "session/fork"
    assert Methods.unstable_agent_method(:session_resume) == "session/resume"
    assert Methods.unstable_protocol_method(:cancel_request) == "$/cancel_request"
  end
end
