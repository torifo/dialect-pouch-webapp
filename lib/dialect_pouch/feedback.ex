defmodule DialectPouch.Feedback do
  @moduledoc """
  User remarks ("物申す") on existing entries.

  A remark publishes immediately (`status: :visible`); identity (nickname or a
  future account) is the safeguard, not pre-moderation. Spam/abuse detection is
  a separate, after-the-fact role: visitors report (`DialectPouch.Reports`) and
  curators hide or restore.
  """
  import Ecto.Query
  alias DialectPouch.Repo
  alias DialectPouch.Feedback.Remark
  alias DialectPouch.{RateLimiter, Reports}

  @max_per_window 5
  @window_ms 60_000

  @doc """
  Create a remark (saved immediately as `:visible`). `rate_key` identifies the
  client (e.g. IP) for throttling.

  Returns `{:ok, remark}` | `{:error, :rate_limited}` | `{:error, changeset}`.
  """
  def create_remark(attrs, rate_key) do
    case RateLimiter.hit("remark:" <> to_string(rate_key), @window_ms, @max_per_window) do
      {:deny, _retry_ms} ->
        {:error, :rate_limited}

      {:allow, _count} ->
        %Remark{}
        |> Remark.changeset(attrs)
        |> Repo.insert()
    end
  end

  @doc "Visible remarks for an entry, newest first."
  def list_remarks(entry_id) do
    Repo.all(
      from r in Remark,
        where: r.entry_id == ^entry_id and r.status == :visible,
        order_by: [desc: r.inserted_at, desc: r.id]
    )
  end

  @doc "Report a remark. See `DialectPouch.Reports`."
  def report_remark(id, address), do: Reports.report(Remark, id, {:visible, :hidden}, address)

  @doc "Remarks that have been reported at least once (for curators)."
  def list_reported do
    Repo.all(
      from r in Remark,
        where: r.reporters != [],
        order_by: [desc: fragment("cardinality(?)", r.reporters), desc: r.inserted_at],
        preload: [:entry]
    )
  end

  @doc "Hide a remark from public view."
  def hide_remark(id), do: update_remark(id, status: :hidden)

  @doc "Restore a hidden remark. Its reports are settled, so counting starts over."
  def unhide_remark(id), do: update_remark(id, status: :visible, reporters: [])

  defp update_remark(id, changes) do
    Repo.get!(Remark, id)
    |> Ecto.Changeset.change(changes)
    |> Repo.update()
  end
end
