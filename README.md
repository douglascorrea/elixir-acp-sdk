# elixir-acp-sdk

Standalone Elixir SDK for the Agent Client Protocol (ACP).

This project is protocol-only. It intentionally excludes gateway concerns such as sandbox policy, approval UX, and provider-specific runtime behavior.

## Status

- ACP stable method coverage: implemented
- ACP unstable method coverage: implemented behind feature gates
- Rust SDK parity model: method routing, optional defaults, extension method handling, stream tap API

## Installation

```elixir
def deps do
  [
    {:elixir_acp_sdk, path: "../elixir-acp-sdk"}
  ]
end
```

## Feature Gates

Feature gates mirror Rust SDK names:

- `:unstable_cancel_request`
- `:unstable_session_fork`
- `:unstable_session_info_update`
- `:unstable_session_list`
- `:unstable_session_model`
- `:unstable_session_resume`
- `:unstable_session_usage`
- `:unstable` (umbrella: enables all above)

If a disabled unstable method is called, the SDK returns `method_not_found` (`-32601`).

## Public API

### Behaviours

- `ElixirAcpSdk.Agent`
- `ElixirAcpSdk.Client`

Optional callbacks default to `method_not_found` for parity with Rust SDK trait defaults.

### Connections

- `ElixirAcpSdk.ClientSideConnection`
- `ElixirAcpSdk.AgentSideConnection`

Both use `ElixirAcpSdk.RpcConnection` internally and support:

- request/notification helpers
- feature inspection
- stream subscriptions (`subscribe/2`)

## Transport

- `ElixirAcpSdk.Transport` behaviour
- `ElixirAcpSdk.Transport.Ndjson` for newline-delimited JSON-RPC over stdio/port

## Schema Source of Truth

Official ACP snapshots are vendored in `priv/schema/`:

- `schema.json`
- `schema.unstable.json`
- `meta.json`
- `meta.unstable.json`

`ElixirAcpSdk.Methods` loads method constants from vendored meta files.

## Parity Notes (vs Rust SDK)

Implemented:

- stable client->agent methods
- stable agent->client methods
- unstable method families with gate checks
- extension routing via underscore-prefixed methods (`_example.com/foo`)
- optional callback defaults returning `method_not_found`
- stream event broadcasting for incoming/outgoing JSON-RPC frames

Not included by design:

- gateway policy/sandbox/approval implementations
- provider-specific command wrappers

## Development

```bash
mix deps.get
mix test
```

