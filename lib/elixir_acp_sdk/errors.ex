defmodule ElixirAcpSdk.Errors do
  @moduledoc """
  JSON-RPC and ACP error helpers.
  """

  @type error_map :: %{required(String.t()) => term()}

  @parse_error -32_700
  @invalid_request -32_600
  @method_not_found -32_601
  @invalid_params -32_602
  @internal_error -32_603
  @auth_required -32_000
  @resource_not_found -32_002
  @request_cancelled -32_800

  @spec parse_error(term()) :: error_map()
  def parse_error(data \\ nil), do: error(@parse_error, "Parse error", data)

  @spec invalid_request(term()) :: error_map()
  def invalid_request(data \\ nil), do: error(@invalid_request, "Invalid request", data)

  @spec method_not_found(term()) :: error_map()
  def method_not_found(data \\ nil), do: error(@method_not_found, "Method not found", data)

  @spec invalid_params(term()) :: error_map()
  def invalid_params(data \\ nil), do: error(@invalid_params, "Invalid params", data)

  @spec internal_error(term()) :: error_map()
  def internal_error(data \\ nil), do: error(@internal_error, "Internal error", data)

  @spec auth_required(term()) :: error_map()
  def auth_required(data \\ nil), do: error(@auth_required, "Authentication required", data)

  @spec resource_not_found(term()) :: error_map()
  def resource_not_found(data \\ nil), do: error(@resource_not_found, "Resource not found", data)

  @spec request_cancelled(term()) :: error_map()
  def request_cancelled(data \\ nil), do: error(@request_cancelled, "Request cancelled", data)

  @spec error(integer(), String.t(), term()) :: error_map()
  def error(code, message, data \\ nil) when is_integer(code) and is_binary(message) do
    base = %{"code" => code, "message" => message}

    case data do
      nil -> base
      _ -> Map.put(base, "data", data)
    end
  end

  @spec normalize(term()) :: error_map()
  def normalize(%{"code" => code, "message" => message} = err)
      when is_integer(code) and is_binary(message) do
    err
  end

  def normalize(%{code: code, message: message} = err)
      when is_integer(code) and is_binary(message) do
    err
    |> Map.new(fn {k, v} -> {to_string(k), v} end)
    |> Map.put("code", code)
    |> Map.put("message", message)
  end

  def normalize(other), do: internal_error(%{reason: inspect(other)})
end
