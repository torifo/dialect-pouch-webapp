defmodule DialectPouch.Dictionary do
  @moduledoc """
  The Dictionary context: dialect entries, their senses/examples, region links,
  and provenance.

  Every entry is created together with its provenance (a hard requirement — no
  entry exists without a recorded source). Only `:published` entries are public;
  `get_published_*` enforces that gate, while the `*_admin` variants see all
  statuses for moderation.
  """
  import Ecto.Query, warn: false

  alias DialectPouch.Repo
  alias DialectPouch.Regions
  alias DialectPouch.Regions.Region
  alias DialectPouch.Reports
  alias DialectPouch.Dictionary.{Entry, EntryRegion, Spelling}

  @preloads [:senses, :examples, :provenance, entry_regions: [region: :parent]]

  @doc """
  Create an entry with its senses/examples/provenance (in `attrs`) and link it
  to the given region ids, atomically.

  `attrs` must include a `provenance` map (enforced by the changeset). A unique
  slug is derived from `attrs.slug` (or the headword) — collisions get a numeric
  suffix so homographs across regions each get a stable permalink.

  Returns `{:ok, entry}` or `{:error, reason}`.
  """
  def create_entry(attrs, region_ids \\ []) do
    attrs = Map.put(attrs, :slug, unique_slug(slug_base(attrs)))

    Repo.transaction(fn ->
      entry =
        %Entry{}
        |> Entry.changeset(attrs)
        |> Repo.insert()
        |> unwrap!()

      Enum.each(region_ids, fn region_id ->
        %EntryRegion{}
        |> EntryRegion.changeset(%{entry_id: entry.id, region_id: region_id})
        |> Repo.insert()
        |> unwrap!()
      end)

      entry
    end)
  end

  defp unwrap!({:ok, struct}), do: struct
  defp unwrap!({:error, changeset}), do: Repo.rollback(changeset)

  defp slug_base(attrs) do
    slug(attrs[:slug] || attrs["slug"] || attrs[:headword] || attrs["headword"] || "")
  end

  @doc "How `text` is written in a permalink. Look entries up by this, not by the raw text."
  def slug(text), do: text |> to_string() |> String.trim() |> String.replace(~r/\s+/u, "-")

  defp unique_slug(base) when base in [nil, ""], do: Ecto.UUID.generate()

  defp unique_slug(base) do
    if Repo.exists?(from e in Entry, where: e.slug == ^base) do
      # base contains no LIKE wildcards in practice (headword + [a-z0-9-] hint).
      n = Repo.one(from e in Entry, where: like(e.slug, ^(base <> "-%")), select: count())
      "#{base}-#{n + 2}"
    else
      base
    end
  end

  @doc "Mark an entry published. Its reports are settled, so counting starts over."
  def publish_entry(%Entry{} = entry) do
    entry |> Ecto.Changeset.change(status: :published, reporters: []) |> Repo.update()
  end

  @doc "Mark an entry rejected (kept, not deleted)."
  def reject_entry(%Entry{} = entry) do
    entry |> Ecto.Changeset.change(status: :rejected) |> Repo.update()
  end

  @doc """
  Report a user post (see `DialectPouch.Reports`). A post hidden this way goes back
  to the curators' queue. Entries from cited sources cannot be reported away.
  """
  def report_entry(%Entry{provenance: %{kind: :user}} = entry, address),
    do: Reports.report(Entry, entry.id, {:published, :draft}, address)

  @doc "Public lookup: only returns a `:published` entry."
  def get_published_by_slug(slug) do
    Repo.one(
      from e in Entry,
        where: e.slug == ^slug and e.status == :published,
        preload: ^@preloads
    )
  end

  @doc "Admin lookup: any status."
  def get_by_slug_admin(slug) do
    Repo.one(from e in Entry, where: e.slug == ^slug, preload: ^@preloads)
  end

  @doc "Admin lookup by id (any status), preloaded."
  def get_entry!(id), do: Entry |> Repo.get!(id) |> Repo.preload(@preloads)

  @doc """
  Query for published entries from cited sources. User posts are public before
  anyone checks them, so they stay out of everything visitors did not ask for:
  the home page, other entries' pages and converted sentences.
  """
  def cited do
    from e in Entry,
      join: p in assoc(e, :provenance),
      where: e.status == :published and p.kind != :user
  end

  @doc """
  A different handful each time, every entry from another region. Only entries
  that show how the word is used.
  """
  def list_featured(limit) do
    one_per_region =
      from e in cited(),
        join: er in assoc(e, :entry_regions),
        join: x in assoc(e, :examples),
        distinct: er.region_id,
        order_by: [er.region_id, fragment("random()")],
        select: %{id: e.id}

    Repo.all(
      from e in Entry,
        join: pick in subquery(one_per_region),
        on: pick.id == e.id,
        order_by: fragment("random()"),
        limit: ^limit,
        preload: ^@preloads
    )
  end

  @doc "Cited entries that mean the same standard-Japanese word as `entry`."
  def list_same_meaning(%Entry{} = entry) do
    lemmas = for %{standard_lemma: l} <- entry.senses, l, v <- Spelling.variants(l), do: v

    Repo.all(
      from e in cited(),
        join: s in assoc(e, :senses),
        where: e.id != ^entry.id and s.standard_lemma in ^lemmas,
        distinct: true,
        order_by: e.headword,
        preload: ^@preloads
    )
  end

  @doc """
  The published entry for `headword` in exactly this region, or nil. With `gloss`,
  only one that has this very meaning.
  """
  def get_in_region(headword, region_path, gloss \\ nil) do
    meaning = if gloss, do: dynamic([sense: s], s.gloss == ^gloss), else: true

    Repo.one(
      from e in Entry,
        join: er in assoc(e, :entry_regions),
        join: r in assoc(er, :region),
        left_join: s in assoc(e, :senses),
        as: :sense,
        where: e.headword == ^headword and r.path == ^region_path and e.status == :published,
        where: ^meaning,
        order_by: e.id,
        limit: 1,
        preload: ^@preloads
    )
  end

  @doc "Which of the standard words `lemmas` have a published entry in the region or beneath it."
  def lemmas_in_subtree(lemmas, region_path) do
    region_ids = Regions.subtree_ids(region_path)

    Repo.all(
      from e in Entry,
        join: s in assoc(e, :senses),
        join: er in assoc(e, :entry_regions),
        where: s.standard_lemma in ^lemmas and er.region_id in ^region_ids,
        where: e.status == :published,
        distinct: true,
        select: s.standard_lemma
    )
  end

  @doc "List unmoderated (draft) entries for curators."
  def list_pending(limit \\ 100) do
    Repo.all(
      from e in Entry,
        where: e.status == :draft,
        order_by: [asc: e.inserted_at],
        limit: ^limit,
        preload: ^@preloads
    )
  end

  @doc "Published user posts for curators: reported ones first, then the newest."
  def list_user_posts(limit \\ 100) do
    Repo.all(
      from e in Entry,
        join: p in assoc(e, :provenance),
        where: e.status == :published and p.kind == :user,
        order_by: [desc: fragment("cardinality(?)", e.reporters), desc: e.inserted_at],
        limit: ^limit,
        preload: ^@preloads
    )
  end

  def count_published,
    do: Repo.one(from e in Entry, where: e.status == :published, select: count())

  @doc "Lightweight list of published slugs + update times for the sitemap."
  def published_slugs do
    Repo.all(
      from e in Entry,
        where: e.status == :published,
        select: %{slug: e.slug, updated_at: e.updated_at},
        order_by: [asc: e.slug]
    )
  end

  @doc """
  Published entries linked to `region_path` or any of its descendants
  (e.g. a prefecture page includes its area sub-regions). `[]` for unknown paths.
  """
  def list_published_in_subtree(region_path, limit \\ 200) do
    case Regions.subtree_ids(region_path) do
      [] ->
        []

      ids ->
        Repo.all(
          from e in Entry,
            join: er in EntryRegion,
            on: er.entry_id == e.id,
            where: er.region_id in ^ids and e.status == :published,
            distinct: true,
            order_by: [asc: e.headword, asc: e.id],
            limit: ^limit,
            preload: ^@preloads
        )
    end
  end

  @doc """
  Published entries per region path, each region including everything beneath it.
  Regions without entries are absent.
  """
  def counts_by_region do
    Repo.all(
      from r in Region,
        join: d in Region,
        on: d.path == r.path or like(d.path, fragment("? || '.%'", r.path)),
        join: er in EntryRegion,
        on: er.region_id == d.id,
        join: e in assoc(er, :entry),
        where: e.status == :published,
        # By id, not by path: sorting text took most of the time.
        group_by: r.id,
        select: {r.path, count(e.id, :distinct)}
    )
    |> Map.new()
  end
end
