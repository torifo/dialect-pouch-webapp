defmodule DialectPouch.Dictionary.Search do
  @moduledoc """
  Full-text search over published dictionary entries.

  Every word of the query has to match somewhere: the headword or reading, a
  meaning, an example, or the name of the region (「沖縄 ありがとう」, 「大阪弁」).
  Parts of words count, found with LIKE over pg_bigm indexes. `Spelling` makes up
  for the different ways to write a word.
  """

  import Ecto.Query, warn: false

  alias DialectPouch.{Regions, Repo}
  alias DialectPouch.Dictionary.{Entry, Spelling}

  @preloads [:senses, :examples, :provenance, entry_regions: [region: :parent]]

  @doc """
  Published entries matching every word of `query`, best matches first (see
  `rank/1`). Returns `[]` for blank queries. Options:
  - `:limit` – maximum number of results (default `50`)
  """
  @spec search(String.t(), keyword()) :: [Entry.t()]
  def search(query, opts \\ []) do
    case String.split(query) do
      [] ->
        []

      words ->
        all_match =
          Enum.reduce(words, dynamic(true), fn w, acc -> dynamic(^acc and ^matches(w)) end)

        total_rank =
          Enum.reduce(words, dynamic(0), fn w, acc -> dynamic(^acc + ^rank(w)) end)

        Repo.all(
          from e in Entry,
            where: e.status == :published,
            where: ^all_match,
            order_by: ^[asc: total_rank, asc: dynamic([e], e.headword)],
            limit: ^Keyword.get(opts, :limit, 50),
            preload: ^@preloads
        )
    end
  end

  defp matches(word) do
    patterns = Spelling.like_patterns(word)
    region_ids = word |> Regions.named() |> Enum.flat_map(&Regions.subtree_ids(&1.path))

    dynamic(
      [e],
      fragment("? LIKE ANY(?)", e.norm, ^patterns) or
        fragment(
          "EXISTS (SELECT 1 FROM senses s WHERE s.entry_id = ? AND s.gloss LIKE ANY(?))",
          e.id,
          ^patterns
        ) or
        fragment(
          "EXISTS (SELECT 1 FROM examples x WHERE x.entry_id = ? AND x.text LIKE ANY(?))",
          e.id,
          ^patterns
        ) or
        fragment(
          "EXISTS (SELECT 1 FROM entry_regions r WHERE r.entry_id = ? AND r.region_id = ANY(?))",
          e.id,
          ^region_ids
        )
    )
  end

  # 0 the dialect word itself, 1 exactly that meaning, 2 the dialect word contains
  # it, 3 the meaning mentions it, 4 only an example or the region matched.
  defp rank(word) do
    forms = Spelling.variants(word)
    patterns = Spelling.like_patterns(word)

    dynamic(
      [e],
      fragment(
        """
        CASE
          WHEN ? = ANY(?) OR ? = ANY(?) THEN 0
          WHEN EXISTS (SELECT 1 FROM senses s WHERE s.entry_id = ? AND s.standard_lemma = ANY(?)) THEN 1
          WHEN ? LIKE ANY(?) THEN 2
          WHEN EXISTS (SELECT 1 FROM senses s WHERE s.entry_id = ? AND s.gloss LIKE ANY(?)) THEN 3
          ELSE 4
        END
        """,
        e.headword,
        ^forms,
        e.reading,
        ^forms,
        e.id,
        ^forms,
        e.norm,
        ^patterns,
        e.id,
        ^patterns
      )
    )
  end
end
