defmodule DialectPouch.Conversion do
  @moduledoc """
  Standard-Japanese → dialect conversion, by **dictionary lookup only**.

  This module never *generates* dialect: every result is backed by a published
  entry with recorded provenance. When nothing matches, the conversion returns
  an empty result rather than a plausible-sounding guess — that "no lies"
  property is the whole point of the app.

  Two entry points:

    * `convert_word/2`   – the primary feature: a standard term → ranked dialect
      candidates (each with regions + provenance).
    * `convert_sentence_by_region/1` – a secondary feature: standard words inside
      free text are replaced, one line per region.
  """

  import Ecto.Query, warn: false

  alias DialectPouch.Repo
  alias DialectPouch.Regions
  alias DialectPouch.Regions.Region
  alias DialectPouch.Dictionary
  alias DialectPouch.Dictionary.{Entry, Spelling}

  # Words that go wrong inside a sentence, found by running 500 everyday sentences
  # through every region. None of this affects `convert_word/2`.
  #
  # Never cut these: a shorter word would match inside (「いくら」 in 「高いくらい」).
  @whole ~w(ありがとうございます ごめんなさい 面倒くさい かわいい 蒸し暑い 違いない いくらい
            ですから いらっしゃいま 入り口 口をき お父さん お母さん 間に合 上手にな つ目
            ください そんなに 本当に もったいない おはようございます なんでも 出かける
            おなかがいっぱい お腹がいっぱい なんだか なんとなく ごちそうさまでした 母の日 父の日
            焼き魚)
  # Only right at the start of a clause (「しかし」, but not in 「もしかして」).
  @opening ~w(そうだ しかし しまった ちゃんと まったく いただきます)
  # The dialect word is used in another way than the standard one it stands for,
  # or the standard one has two readings (「辛い」).
  @unfit ~w(しよう もらう どうした わかった よくできた めんどう いい加減 辛い 歌 ください 遅い かえる カエル)
  @unfit_pairs [
    {"そうだ", "げな"},
    {"違う", "うんにゃ"},
    {"面倒", "よだきい"},
    {"行く", "来る"},
    {"行く", "くる"},
    {"とても", "めったに"},
    {"そんなに", "あんなに"},
    {"そんなに", "ほんに"}
  ]

  @katakana List.to_string(Enum.to_list(?ァ..?ヶ))

  @typedoc "A dialect candidate for a standard word."
  @type candidate :: %{
          headword: String.t(),
          reading: String.t() | nil,
          slug: String.t(),
          gloss: String.t() | nil,
          regions: [String.t()],
          provenance: provenance_info() | nil
        }

  @type provenance_info :: %{
          kind: atom() | nil,
          reliability: atom() | nil,
          source_platform: String.t() | nil,
          source_url: String.t() | nil,
          source_license: String.t() | nil,
          observed_at: Date.t() | nil
        }

  @typedoc "A segment produced by `convert_sentence_by_region/1`."
  @type segment ::
          {:plain, binary()}
          | {:match, %{standard: binary(), dialects: [binary()], chosen: binary()}}

  @doc """
  The standard word a meaning starts with, used for lookups: 「〜だから（理由）」 and
  「だから・なので」 both give 「だから」.
  """
  @spec primary_lemma(String.t()) :: String.t()
  def primary_lemma(meaning) do
    meaning
    |> String.split(~r/[・、（(\s]/u, parts: 2)
    |> hd()
    |> String.trim_leading("〜")
  end

  @doc """
  Normalize a standard-Japanese term for comparison/lookup.

  Trims surrounding whitespace, drops a leading "〜" (a common lemma marker),
  and lowercases (matters only for embedded latin characters).
  """
  @spec normalize(String.t() | nil) :: String.t()
  def normalize(nil), do: ""

  def normalize(input) when is_binary(input) do
    input
    |> String.trim()
    |> String.replace_leading("〜", "")
    |> String.trim()
    |> String.downcase()
  end

  @doc """
  Standard word → dialect candidates (primary feature).

  Matches **published** entries that have a sense whose `standard_lemma` equals
  the normalized term (these come first), or whose `gloss` contains it, in any
  spelling (`Spelling`).
  When `region_path` is non-nil, results are limited to entries linked to a
  region in that path's subtree (`Regions.subtree_ids/1`); an empty/invalid
  subtree yields `[]`.

  Returns a (deduplicated) list of `t:candidate/0`. Returns `[]` for a blank
  term or when nothing matches — no generation.
  """
  @spec convert_word(String.t() | nil, String.t() | nil) :: [candidate()]
  def convert_word(standard, region_path \\ nil) do
    term = normalize(standard)

    cond do
      term == "" ->
        []

      true ->
        case region_filter(region_path) do
          :no_filter -> run_word_query(term, nil)
          {:ids, []} -> []
          {:ids, ids} -> run_word_query(term, ids)
        end
    end
  end

  defp run_word_query(term, region_ids) do
    forms = Spelling.variants(term)

    base =
      from e in Entry,
        where: e.status == :published,
        join: s in assoc(e, :senses),
        on:
          s.standard_lemma in ^forms or
            fragment("? LIKE ANY(?)", s.gloss, ^Spelling.like_patterns(term)),
        distinct: true,
        order_by: [asc: e.headword],
        preload: [:senses, :provenance, entry_regions: [region: :parent]]

    query =
      case region_ids do
        nil ->
          base

        ids ->
          from [e, _s] in base,
            join: er in assoc(e, :entry_regions),
            on: er.region_id in ^ids
      end

    query
    |> Repo.all()
    |> Enum.sort_by(fn e -> Enum.any?(e.senses, &(&1.standard_lemma in forms)) end, :desc)
    |> Enum.map(&to_candidate(&1, forms))
  end

  defp to_candidate(%Entry{} = entry, forms) do
    %{
      headword: entry.headword,
      reading: entry.reading,
      slug: entry.slug,
      gloss: pick_gloss(entry.senses, forms),
      regions: Enum.map(entry.entry_regions, &Regions.full_name(&1.region)),
      provenance: provenance_info(entry.provenance)
    }
  end

  # Prefer the sense whose standard_lemma matches; otherwise the first gloss.
  defp pick_gloss(senses, forms) do
    sense = Enum.find(senses, List.first(senses), &(&1.standard_lemma in forms))
    sense && sense.gloss
  end

  defp provenance_info(nil), do: nil

  defp provenance_info(p) do
    %{
      kind: p.kind,
      reliability: p.reliability,
      source_platform: p.source_platform,
      source_url: p.source_url,
      source_license: p.source_license,
      observed_at: p.observed_at
    }
  end

  @doc """
  Replaces the standard words in `text`, once for every region that has a word for
  at least one of them. Regions are never mixed in one line: nobody speaks that way.

  Morphology-free: at each position the longest word that fits is taken (see
  `fits?/3`). Returns `{region, segments}` pairs (`:parent` loaded): replaced spans
  are `{:match, %{standard, dialects, chosen}}` (`dialects` = all candidate
  headwords, `chosen` = the first); everything else is `{:plain, _}`, unchanged.
  """
  @spec convert_sentence_by_region(String.t()) :: [{Region.t(), [segment()]}]
  def convert_sentence_by_region(text) do
    regions = Map.new(Repo.all(from r in Region, preload: :parent), &{&1.id, &1})

    for {id, pairs} <- Enum.group_by(word_pairs(text), &elem(&1, 0), &Tuple.delete_at(&1, 0)),
        segments = replace(text, pairs),
        Enum.any?(segments, &match?({:match, _}, &1)),
        do: {regions[id], segments}
  end

  # {region id, standard lemma, headword}, for the words that turn up in `text` in
  # some spelling. Trying all of them at every position takes most of a second.
  defp word_pairs(text) do
    spellings = text |> Spelling.variants() |> Enum.join("\n") |> Spelling.hiragana()

    Repo.all(
      from e in Dictionary.cited(),
        join: s in assoc(e, :senses),
        join: er in assoc(e, :entry_regions),
        where: s.standard_lemma != "" and s.in_sentences,
        where:
          fragment(
            "strpos(?, translate(?, ?, ?)) > 0",
            ^spellings,
            s.standard_lemma,
            ^@katakana,
            ^Spelling.hiragana(@katakana)
          ),
        order_by: e.headword,
        select: {er.region_id, s.standard_lemma, e.headword}
    )
  end

  defp replace(text, pairs) do
    words =
      for {lemma, headword} <- pairs, fits_sentences?(lemma, headword), reduce: %{} do
        acc ->
          Enum.reduce(sentence_forms(lemma), acc, fn form, acc ->
            Map.update(acc, form, [headword], &Enum.uniq(&1 ++ [headword]))
          end)
      end

    longest_first =
      Map.new(@whole, &{&1, []})
      |> Map.merge(words)
      |> Enum.sort_by(fn {form, _} -> String.length(form) end, :desc)

    text |> scan("", longest_first, []) |> Enum.reverse()
  end

  # `before` is the character just before `rest`.
  defp scan("", _before, _words, acc), do: acc

  defp scan(rest, before, words, acc) do
    case Enum.find(words, fn {form, _} -> fits?(before, rest, form) end) do
      nil ->
        {char, rest} = String.next_grapheme(rest)
        scan(rest, char, words, add_plain(acc, char))

      {form, dialects} ->
        acc =
          case dialects do
            [] -> add_plain(acc, form)
            [first | _] -> [{:match, %{standard: form, dialects: dialects, chosen: first}} | acc]
          end

        scan(String.replace_prefix(rest, form, ""), String.last(form), words, acc)
    end
  end

  defp add_plain([{:plain, text} | acc], char), do: [{:plain, text <> char} | acc]
  defp add_plain(acc, char), do: [{:plain, char} | acc]

  # 「好きだから」 needs a word that brings its own 「だ」: 「好きじゃけえ」, not 「好きけん」.
  # 「ばってん」 follows the word as it is: 「雨ばってん」.
  defp fits_sentences?(lemma, headword) when lemma in ~w(だから だけど),
    do: headword =~ ~r/^(だ|じゃ|や|ばってん)/u

  defp fits_sentences?(lemma, headword),
    do: lemma not in @unfit and {lemma, headword} not in @unfit_pairs

  # The spellings of a lemma that are safe to replace inside a sentence. Short
  # hiragana turns up in the middle of other words (「だめ」 in 「まだめんどう」).
  defp sentence_forms(lemma) do
    Enum.filter(Spelling.variants(lemma), fn form ->
      not (form =~ ~r/^[ぁ-ゖー？]+$/u) or (form == lemma and String.length(form) > 2)
    end)
  end

  defp fits?(before, rest, form) do
    next = rest |> String.replace_prefix(form, "") |> String.first()

    # 「強くて」 is a form of 「強い」, not the adverb 「強く」.
    String.starts_with?(rest, form) and
      not (String.ends_with?(form, "く") and next == "て") and
      (form in @whole or
         (not joined?(before, String.first(form)) and not joined?(String.last(form), next))) and
      (form not in @opening or before =~ ~r/^[\s、。！？!?「（(…]?$/u)
  end

  # Kanji next to kanji, or katakana next to katakana, is one word: 「東」 is not a
  # word in 「東京」. Nor does a word start after 「っ」 (「すぐに」 in 「まっすぐに」), or
  # with the kanji after a polite 「お」 (「茶」 in 「お茶」).
  defp joined?(left, right), do: "#{left}#{right}" =~ ~r/^(\p{Han}{2}|[ァ-ヶー]{2}|っ.|[おご]\p{Han})$/u

  # nil path → no region restriction; otherwise resolve the subtree ids.
  defp region_filter(nil), do: :no_filter
  defp region_filter(""), do: :no_filter
  defp region_filter(path) when is_binary(path), do: {:ids, Regions.subtree_ids(path)}
end
