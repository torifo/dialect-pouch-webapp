defmodule DialectPouch.Contributions do
  @moduledoc """
  User contributions.

  A submission is saved as an `Entry` with provenance `kind: :user`. With a
  nickname it is public right away; without one it stays a `:draft` until a
  curator approves it. Submissions are rate-limited per client.
  """
  alias DialectPouch.{Conversion, Dictionary, Regions, RateLimiter}
  alias DialectPouch.Dictionary.Spelling

  @max_per_window 5
  @window_ms 60_000

  # Standard words that many prefectures say in their own way: good to ask about.
  # Chosen by hand from the meanings found in seven prefectures or more.
  @askable ~w(捨てる くすぐったい 片付ける 疲れた 冷たい 壊れる とても たくさん ありがとう
              正座 ものもらい だらしない 腹が立つ ずるい うるさい 触る 柔らかい 小さい 大きい
              怖い 赤ん坊 嘘 もったいない 恥ずかしい 最下位 汚い ふざける つねる とうもろこし
              みっともない 一昨日 背負う 雷 うらやましい まぶしい 久しぶり 大丈夫 弱虫 青あざ
              面倒くさい 面白い 驚く 自転車 いらっしゃい 帰る 少し)

  @doc """
  Create a user submission. `rate_key` identifies the client (e.g. IP) for
  throttling.

  Returns `{:ok, entry}` | `{:error, :rate_limited}` |
  `{:error, :invalid, missing_fields}` | `{:error, :standard}` when the word only
  repeats its meaning | `{:error, :exists, entry}` when the same word is already
  public for that region and meaning | `{:error, changeset}`.
  """
  def create_submission(attrs, rate_key) do
    case RateLimiter.hit("contribute:" <> to_string(rate_key), @window_ms, @max_per_window) do
      {:deny, _retry_ms} -> {:error, :rate_limited}
      {:allow, _count} -> do_create(attrs)
    end
  end

  @doc """
  Standard words that nobody has given a dialect word for in this region yet.
  They come in the same order all day, starting somewhere else in each region.
  """
  def questions(region_path) do
    known =
      Dictionary.lemmas_in_subtree(Enum.flat_map(@askable, &Spelling.variants/1), region_path)

    start = :erlang.phash2({region_path, Date.utc_today()}, length(@askable))
    {before, from_start} = Enum.split(@askable, start)

    Enum.reject(from_start ++ before, &same_word?(&1, known))
  end

  @doc "Whether `entry` is a dialect word for `question`, one of `questions/1`."
  def answers?(entry, question),
    do: same_word?(question, Enum.map(entry.senses, & &1.standard_lemma))

  defp same_word?(word, lemmas), do: Enum.any?(Spelling.variants(word), &(&1 in lemmas))

  defp do_create(attrs) do
    headword = field(attrs, :headword)
    meaning = field(attrs, :meaning)
    region_path = field(attrs, :region_path)
    reading = field(attrs, :reading)
    example = field(attrs, :example)
    nickname = field(attrs, :nickname)

    missing =
      [headword: headword, meaning: meaning, region_path: region_path]
      |> Enum.filter(fn {_k, v} -> blank?(v) end)
      |> Enum.map(&elem(&1, 0))

    region = if blank?(region_path), do: nil, else: Regions.get_region_by_path(region_path)

    cond do
      missing != [] ->
        {:error, :invalid, missing}

      is_nil(region) ->
        {:error, :invalid, [:region_path]}

      headword == meaning ->
        {:error, :standard}

      same = Dictionary.get_in_region(headword, region.path, meaning) ->
        # shortcut: two people sending the same word in the same moment both get
        # through; needs a unique index if such pairs ever show up.
        {:error, :exists, same}

      true ->
        status = if blank?(nickname), do: :draft, else: :published

        %{
          headword: headword,
          reading: reading,
          status: status,
          senses: [%{gloss: meaning, standard_lemma: Conversion.primary_lemma(meaning)}],
          examples: if(blank?(example), do: [], else: [%{text: example}]),
          provenance: %{
            kind: :user,
            reliability: :community,
            observed_author: if(blank?(nickname), do: nil, else: nickname),
            source_platform: "user"
          }
        }
        |> Dictionary.create_entry([region.id])
    end
  end

  defp field(attrs, key) do
    (Map.get(attrs, key) || Map.get(attrs, to_string(key)))
    |> clean()
  end

  defp clean(s) when is_binary(s), do: String.trim(s)
  defp clean(other), do: other

  defp blank?(v), do: v in [nil, ""]
end
