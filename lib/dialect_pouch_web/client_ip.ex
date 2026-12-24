defmodule DialectPouchWeb.ClientIP do
  @moduledoc """
  The visitor's address, used as the key for rate limits.

  In production every connection comes from nginx, so the TCP peer is the same
  for everyone. nginx overwrites `X-Real-IP` with the address it saw, so a
  visitor cannot forge it.
  """

  @header "x-real-ip"

  def from_conn(conn) do
    case Plug.Conn.get_req_header(conn, @header) do
      [ip | _] -> ip
      [] -> format(conn.remote_ip)
    end
  end

  @doc "Only in `mount`. The socket needs `:x_headers` and `:peer_data` in its `connect_info`."
  def from_socket(socket) do
    headers = Phoenix.LiveView.get_connect_info(socket, :x_headers) || []

    case List.keyfind(headers, @header, 0) do
      {_, ip} -> ip
      nil -> format(Phoenix.LiveView.get_connect_info(socket, :peer_data).address)
    end
  end

  defp format(address), do: address |> :inet.ntoa() |> to_string()
end
