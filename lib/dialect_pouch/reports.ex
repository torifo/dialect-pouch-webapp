defmodule DialectPouch.Reports do
  @moduledoc """
  Visitors' reports on user posts (entries and remarks).

  A post remembers which addresses reported it, each one once. The third takes
  the post out of public view until a curator decides; nothing is deleted.
  """
  import Ecto.Query

  alias DialectPouch.Repo

  @hide_at 3

  @doc """
  Reports a `schema` post for the visitor at `address`. Only posts whose status is
  `visible` count, so a post a curator has taken down stays as it is.
  """
  def report(schema, id, {visible, hidden}, address) do
    reporter = fingerprint(address)

    # In SQL the right-hand side sees the row as it was, before this report.
    Repo.update_all(
      from(p in schema,
        where: p.id == ^id and p.status == ^visible and ^reporter not in p.reporters,
        update: [
          push: [reporters: ^reporter],
          set: [
            status:
              fragment(
                "CASE WHEN cardinality(?) >= ? THEN ? ELSE ? END",
                p.reporters,
                ^(@hide_at - 1),
                ^to_string(hidden),
                p.status
              )
          ]
        ]
      ),
      []
    )

    :ok
  end

  # Addresses are personal: keep a keyed hash, which cannot be turned back.
  defp fingerprint(address) do
    secret = DialectPouchWeb.Endpoint.config(:secret_key_base)
    :hmac |> :crypto.mac(:sha256, secret, address) |> Base.encode64()
  end
end
