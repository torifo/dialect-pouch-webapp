defmodule DialectPouch.Dictionary.Spelling do
  @moduledoc """
  Other ways to write the same standard-Japanese word, so that a lookup does not
  depend on how it was typed: 「こわい」 finds 「怖い」, 「ナマラ」 finds 「なまら」.

  Kana is converted by rule. Kanji needs the list below: words that appear in
  the meanings and are often typed both ways.
  """

  # 「熱い」と「暑い」のように意味が違うものは、行を分ける。
  @same_word [
    ~w(だめ 駄目 ダメ),
    ~w(いい 良い よい),
    ~w(ばか 馬鹿 バカ),
    ~w(こども 子供 子ども),
    ~w(かたづける 片付ける 片づける),
    ~w(たくさん 沢山),
    ~w(すごい 凄い),
    ~w(かわいい 可愛い),
    ~w(うそ 嘘),
    ~w(こわい 怖い),
    ~w(ほんとう 本当),
    ~w(おいしい 美味しい),
    ~w(わたし 私),
    ~w(さむい 寒い),
    ~w(あつい 熱い),
    ~w(あつい 暑い),
    ~w(あたたかい 温かい),
    ~w(あたたかい 暖かい),
    ~w(つめたい 冷たい),
    ~w(つかれた 疲れた),
    ~w(つかれる 疲れる),
    ~w(すてる 捨てる),
    ~w(こわす 壊す),
    ~w(さわる 触る),
    ~w(すわる 座る),
    ~w(はしる 走る),
    ~w(あるく 歩く),
    ~w(かえる 帰る),
    ~w(はやく 早く),
    ~w(ちがう 違う),
    ~w(はなす 話す),
    ~w(しゃべる 喋る),
    ~w(おしえる 教える),
    ~w(がんばる 頑張る),
    ~w(ともだち 友達),
    ~w(おかあさん お母さん),
    ~w(おとうさん お父さん),
    ~w(あした 明日),
    ~w(きのう 昨日),
    ~w(おもしろい 面白い),
    ~w(むずかしい 難しい),
    ~w(はずかしい 恥ずかしい),
    ~w(くやしい 悔しい),
    ~w(なつかしい 懐かしい),
    ~w(さびしい 寂しい),
    ~w(いそがしい 忙しい),
    ~w(ちいさい 小さい),
    ~w(めんどう 面倒),
    ~w(いっしょに 一緒に),
    ~w(だいじょうぶ 大丈夫)
  ]

  @doc "`word` followed by its other spellings."
  def variants(word) do
    hiragana = hiragana(word)

    listed =
      for typed <- [word, hiragana],
          forms <- @same_word,
          form <- forms,
          String.contains?(typed, form),
          other <- forms,
          do: String.replace(typed, form, other)

    katakana = Enum.map([hiragana | listed], &shift(&1, ?ぁ..?ゖ, 0x60))

    Enum.uniq([word, String.downcase(word), hiragana] ++ listed ++ katakana)
  end

  @doc "`text` with its katakana as hiragana."
  def hiragana(text), do: shift(text, ?ァ..?ヶ, -0x60)

  @doc "LIKE patterns for text that contains `word` in any of its spellings."
  def like_patterns(word), do: Enum.map(variants(word), &("%" <> escape_like(&1) <> "%"))

  @doc "Escapes the LIKE wildcards (PostgreSQL's default escape character is the backslash)."
  def escape_like(text), do: String.replace(text, ["\\", "%", "_"], &("\\" <> &1))

  # U+3041–3096 (hiragana) and U+30A1–30F6 (katakana) run in parallel, 0x60 apart.
  defp shift(text, range, offset) do
    for <<c::utf8 <- text>>, into: "", do: <<if(c in range, do: c + offset, else: c)::utf8>>
  end
end
