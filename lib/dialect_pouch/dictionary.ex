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

  @doc "What a list of entries needs to have loaded."
  def preloads, do: @preloads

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
    Enum.find_value(Stream.iterate(1, &(&1 + 1)), fn n ->
      slug = if n == 1, do: base, else: "#{base}-#{n}"
      unless Repo.exists?(from e in Entry, where: e.slug == ^slug), do: slug
    end)
  end

  @doc """
  Publish a draft. Its reports are settled, so counting starts over. Returns
  `{:error, :duplicate}` when the same word is already public for that region and
  meaning, `{:error, :stale}` when the entry is no longer a draft.
  """
  def publish_entry(%Entry{} = entry) do
    if already_published?(entry),
      do: {:error, :duplicate},
      else: change_status(entry, :draft, status: :published, reporters: [])
  end

  # People without a nickname do not see their word appear, and send it again.
  defp already_published?(%Entry{status: :draft} = entry) do
    entry = Repo.preload(entry, [:senses, entry_regions: :region])

    Enum.any?(
      for er <- entry.entry_regions,
          sense <- entry.senses,
          found = get_in_region(entry.headword, er.region.path, sense.gloss),
          do: found.id != entry.id
    )
  end

  defp already_published?(_entry), do: false

  @doc """
  Mark an entry rejected (kept, not deleted). `{:error, :stale}` when its status
  changed since it was loaded.
  """
  def reject_entry(%Entry{} = entry), do: change_status(entry, entry.status, status: :rejected)

  # Another tab may have dealt with the entry in the meantime.
  defp change_status(entry, from, changes) do
    query = from e in Entry, where: e.id == ^entry.id and e.status == ^from
    changes = [updated_at: DateTime.utc_now(:second)] ++ changes

    case Repo.update_all(query, set: changes) do
      {1, _} -> {:ok, struct!(entry, changes)}
      {0, _} -> {:error, :stale}
    end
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

  # The words taken from Wikipedia articles in one go. Each page says little more
  # than the article did, and there are over nine thousand of them: soon after
  # they went up, Google began to drop pages all over the domain.
  @bulk_platform "wikipedia"
  @bulk_date ~D[2026-12-25]

  @doc "Should search engines list this entry's page? Confirming a word brings it back."
  def for_search?(%Entry{provenance: p}) do
    p.reliability == :verified or p.source_platform != @bulk_platform or
      p.observed_at != @bulk_date
  end

  @doc "Slugs and update times of the published entries that `for_search?/1`, for the sitemap."
  def search_slugs do
    Repo.all(
      from e in Entry,
        join: p in assoc(e, :provenance),
        where: e.status == :published,
        where:
          p.reliability == :verified or is_nil(p.source_platform) or is_nil(p.observed_at) or
            p.source_platform != @bulk_platform or p.observed_at != ^@bulk_date,
        select: %{slug: e.slug, updated_at: e.updated_at},
        order_by: [asc: e.slug]
    )
  end

  @katakana List.to_string(Enum.to_list(?ァ..?ヶ))
  @rows ~w(あぁいぃうぅえぇおぉゔ かがきぎくぐけげこごゕゖ さざしじすずせぜそぞ ただちぢつづてでとどっ なにぬねの
           はばぱひびぴふぶぷへべぺほぼぽ まみむめも やゃゆゅよょ らりるれろ わゎゐゑをん)
  @initials Enum.join(@rows)
  @labels Enum.map_join(@rows, &String.duplicate(String.first(&1), String.length(&1)))

  @doc """
  Published entries of `region_path` and everything beneath it (a prefecture page
  includes its areas), by reading. `row` narrows them to one kana row, as in
  `count_by_row/1`. `[]` for unknown paths.
  """
  def list_published_in_subtree(region_path, limit, row \\ nil) do
    in_row = if row, do: dynamic(^row_of() == ^row), else: true

    Repo.all(
      from e in published_in_subtree(region_path),
        where: ^in_row,
        order_by: ^[asc: kana(), asc: dynamic([e], e.id)],
        limit: ^limit,
        preload: ^@preloads
    )
  end

  @doc "How many of those entries start with each kana row: 「か」 for か to ご, 「その他」 for the rest."
  def count_by_row(region_path) do
    rows = select(published_in_subtree(region_path), ^%{row: row_of()})

    Repo.all(from w in subquery(rows), group_by: w.row, select: {w.row, count()}) |> Map.new()
  end

  # Entries may sit in more than one region: a subquery, so that each comes once.
  defp published_in_subtree(region_path) do
    ids = Regions.subtree_ids(region_path)
    links = from er in EntryRegion, where: er.region_id in ^ids, select: er.entry_id
    from e in Entry, where: e.status == :published and e.id in subquery(links)
  end

  defp kana do
    dynamic(
      [e],
      fragment(
        "translate(normalize(coalesce(nullif(?, ''), ?), NFKC), ?, ?) COLLATE \"C\"",
        e.reading,
        e.headword,
        ^@katakana,
        ^Spelling.hiragana(@katakana)
      )
    )
  end

  defp row_of do
    dynamic(
      fragment(
        "coalesce(substring(translate(left(?, 1), ?, ?) from '^[あかさたなはまやらわ]'), 'その他')",
        ^kana(),
        ^@initials,
        ^@labels
      )
    )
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
