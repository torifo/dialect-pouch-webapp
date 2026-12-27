defmodule DialectPouch.ConversionTest do
  use DialectPouch.DataCase, async: true

  alias DialectPouch.{Conversion, Dictionary, Regions}

  setup do
    {:ok, jp} = Regions.create_region(%{name: "日本", level: :country, path: "jp"})

    {:ok, hiro} =
      Regions.create_region(%{
        name: "広島県",
        level: :prefecture,
        path: "jp.hiroshima",
        parent_id: jp.id
      })

    {:ok, hok} =
      Regions.create_region(%{
        name: "北海道",
        level: :prefecture,
        path: "jp.hokkaido",
        parent_id: jp.id
      })

    %{jp: jp, hiro: hiro, hok: hok}
  end

  defp pub!(headword, lemma, slug, region_ids) do
    {:ok, e} =
      Dictionary.create_entry(
        %{
          headword: headword,
          slug: slug,
          senses: [%{gloss: lemma, standard_lemma: lemma}],
          provenance: %{kind: :community, reliability: :unverified, source_platform: "wikipedia"}
        },
        region_ids
      )

    {:ok, e} = Dictionary.publish_entry(e)
    e
  end

  describe "convert_word/2" do
    test "returns dialect candidates across regions for a standard word", %{hiro: hiro, hok: hok} do
      pub!("わや", "とても", "わや-hiroshima", [hiro.id])
      pub!("なまら", "とても", "なまら-hokkaido", [hok.id])

      candidates = Conversion.convert_word("とても")
      headwords = candidates |> Enum.map(& &1.headword) |> Enum.sort()
      assert headwords == ["なまら", "わや"]
      # each candidate carries provenance + region
      assert Enum.all?(candidates, &(&1.provenance != nil and &1.regions != []))
    end

    test "filters by region subtree", %{hiro: hiro, hok: hok} do
      pub!("わや", "とても", "わや-hiroshima", [hiro.id])
      pub!("なまら", "とても", "なまら-hokkaido", [hok.id])

      assert [%{headword: "わや"}] = Conversion.convert_word("とても", "jp.hiroshima")
    end

    test "returns [] when no data (never invents)", %{} do
      assert Conversion.convert_word("そんざいしない語") == []
    end

    test "returns [] for blank input" do
      assert Conversion.convert_word("") == []
      assert Conversion.convert_word("   ") == []
    end

    test "finds a meaning however it was typed, exact meanings first", %{hiro: hiro, hok: hok} do
      pub!("えずい", "怖い", "えずい-x", [hiro.id])
      pub!("あかん", "駄目", "あかん-x", [hiro.id])
      pub!("いたむ", "だめになる", "いたむ-x", [hok.id])

      assert [%{headword: "えずい"}] = Conversion.convert_word("こわい")
      assert ["あかん", "いたむ"] = "ダメ" |> Conversion.convert_word() |> Enum.map(& &1.headword)
    end

    test "preserves uppercase lemmas and returns the source struct", %{hok: hok} do
      pub!("汽車", "JR", "kisha", [hok.id])

      assert [%{headword: "汽車", provenance: %Dictionary.Provenance{kind: :community}}] =
               Conversion.convert_word(" 〜JR ")
    end

    test "normalizes a leading 〜", %{hiro: hiro} do
      pub!("じゃけえ", "だから", "じゃけえ-hiroshima", [hiro.id])
      assert [%{headword: "じゃけえ"}] = Conversion.convert_word("〜だから")
    end
  end

  describe "convert_sentence_by_region/1" do
    test "gives one line per region, never mixing their words", %{hiro: hiro, hok: hok} do
      pub!("ぶち", "とても", "ぶち-hiroshima", [hiro.id])
      pub!("なまら", "とても", "なまら-hokkaido", [hok.id])
      pub!("しばれる", "寒い", "しばれる-hokkaido", [hok.id])

      assert lines("今日はとても寒い") == %{"広島県" => "今日はぶち寒い", "北海道" => "今日はなまらしばれる"}
    end

    test "leaves out regions without a word for the sentence", %{hiro: hiro} do
      pub!("ぶち", "とても", "ぶち-hiroshima", [hiro.id])
      assert Conversion.convert_sentence_by_region("なにもない") == []
      assert Conversion.convert_sentence_by_region("") == []
    end

    test "never cuts into another word", %{hiro: hiro} do
      words = [
        {"あがり", "東"},
        {"と", "の"},
        {"ばってん", "しかし"},
        {"おらん", "いない"},
        {"なんぼ", "いくら"},
        {"おおきに", "ありがとう"},
        {"いっき", "すぐに"},
        {"こぴっと", "ちゃんと"},
        {"さー", "茶"},
        {"ほんなこつ", "本当"},
        {"げぇに", "強く"},
        {"どんびき", "カエル"},
        {"ほなけんど", "だけど"},
        {"なんや", "なんだ"}
      ]

      for {{word, lemma}, n} <- Enum.with_index(words), do: pub!(word, lemma, "w-#{n}", [hiro.id])

      for text <- ~w(東京の家 もしかして 間違いない 高いくらい ありがとうございます まっすぐに 赤ちゃんと お茶 本当に
                      風が強くて 家へ帰る 好きだけど なんだか) do
        assert Conversion.convert_sentence_by_region(text) == [], text
      end

      assert lines("しかし、東には誰もいない") == %{"広島県" => "ばってん、あがりには誰もおらん"}

      pub!("ばってん", "だけど", "w-but", [hiro.id])
      assert lines("雨だけど") == %{"広島県" => "雨ばってん"}
    end

    test "a word marked as unfit is found by meaning, but not put into sentences", %{hiro: hiro} do
      {:ok, _} =
        Dictionary.create_entry(
          %{
            headword: "えらい",
            status: :published,
            senses: [%{gloss: "大変", standard_lemma: "大変", in_sentences: false}],
            provenance: %{kind: :community, reliability: :unverified}
          },
          [hiro.id]
        )

      assert Conversion.convert_sentence_by_region("仕事が大変だ") == []
      assert [%{headword: "えらい"}] = Conversion.convert_word("大変")
    end

    test "words are found in the sentence however either is written", %{hiro: hiro} do
      pub!("おとろしい", "こわい", "w-1", [hiro.id])
      pub!("ごもく", "ゴミ", "w-2", [hiro.id])
      assert lines("こわい犬") == %{"広島県" => "おとろしい犬"}
      assert lines("怖い犬") == %{"広島県" => "おとろしい犬"}
      assert lines("ゴミを出す") == %{"広島県" => "ごもくを出す"}

      pub!("なげる", "ゴミを捨てる", "w-3", [hiro.id])
      assert lines("ごみを捨てる。") == %{"広島県" => "なげる。"}
    end

    test "user posts are not used: a sentence cannot show where a word is from", %{hiro: hiro} do
      {:ok, _} =
        Dictionary.create_entry(
          %{
            headword: "いたずら",
            status: :published,
            senses: [%{gloss: "とても", standard_lemma: "とても"}],
            provenance: %{kind: :user, reliability: :community}
          },
          [hiro.id]
        )

      assert Conversion.convert_sentence_by_region("とてもうまい") == []
      assert [%{headword: "いたずら"}] = Conversion.convert_word("とても")
    end
  end

  # %{"広島県" => "今日はぶち寒い"}
  defp lines(text) do
    Map.new(Conversion.convert_sentence_by_region(text), fn {region, segments} ->
      {region.name,
       Enum.map_join(segments, fn
         {:plain, plain} -> plain
         {:match, match} -> match.chosen
       end)}
    end)
  end
end
