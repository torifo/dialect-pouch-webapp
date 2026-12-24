defmodule DialectPouch.Dictionary.SearchTest do
  use DialectPouch.DataCase, async: true

  alias DialectPouch.{Dictionary, Regions}
  alias DialectPouch.Dictionary.Search

  defp pub!(overrides, region_ids \\ []) do
    base = %{
      headword: "X",
      reading: "x",
      senses: [%{gloss: "意味", standard_lemma: "意味"}],
      provenance: %{kind: :community, reliability: :unverified}
    }

    {:ok, e} = Dictionary.create_entry(Map.merge(base, overrides), region_ids)
    {:ok, e} = Dictionary.publish_entry(e)
    e
  end

  test "blank query returns []" do
    pub!(%{})
    assert Search.search("") == []
    assert Search.search("   ") == []
  end

  test "matches by headword" do
    pub!(%{headword: "なまら", reading: "なまら", slug: "なまら-hokkaido"})
    assert [e] = Search.search("なまら")
    assert e.headword == "なまら"
  end

  test "matches by sense gloss (standard meaning)" do
    pub!(%{
      headword: "だんだん",
      slug: "だんだん-ehime",
      senses: [%{gloss: "ありがとう", standard_lemma: "ありがとう"}]
    })

    assert [e] = Search.search("ありがとう")
    assert e.headword == "だんだん"
  end

  test "matches by example sentence" do
    pub!(%{headword: "なまら", slug: "なまら-x", examples: [%{text: "ここの海は広い"}]})
    assert [%{headword: "なまら"}] = Search.search("ここの海")
  end

  test "hiragana and katakana find each other" do
    pub!(%{headword: "なまら", reading: "なまら", slug: "なまら-x"})
    pub!(%{headword: "ゲッパ", reading: "ゲッパ", slug: "ゲッパ-x"})
    assert [%{headword: "なまら"}] = Search.search("ナマラ")
    assert [%{headword: "ゲッパ"}] = Search.search("げっぱ")
  end

  test "a meaning is found in kanji or kana" do
    pub!(%{headword: "えずい", slug: "えずい-x", senses: [%{gloss: "怖い"}]})
    for typed <- ~w(こわい コワイ 怖い), do: assert([%{headword: "えずい"}] = Search.search(typed))
  end

  test "every word has to match, and a region counts" do
    {:ok, jp} = Regions.create_region(%{name: "日本", level: :country, path: "jp"})
    attrs = %{name: "大阪府", level: :prefecture, path: "jp.osaka", parent_id: jp.id}
    {:ok, osaka} = Regions.create_region(attrs)

    pub!(%{headword: "おおきに", slug: "a", senses: [%{gloss: "ありがとう"}]}, [osaka.id])
    pub!(%{headword: "めっちゃ", slug: "b", senses: [%{gloss: "とても"}]}, [osaka.id])
    pub!(%{headword: "だんだん", slug: "c", senses: [%{gloss: "ありがとう"}]}, [jp.id])

    found = fn query -> query |> Search.search() |> Enum.map(& &1.headword) end
    assert found.("大阪弁") == ["おおきに", "めっちゃ"]
    assert found.("大阪　ありがとう") == ["おおきに"]
    assert found.("日本") == []
  end

  test "best matches first: the word, its exact meaning, then mentions" do
    pub!(%{headword: "あ", slug: "a", senses: [%{gloss: "いいこと"}]})
    pub!(%{headword: "よかいい", slug: "b", senses: [%{gloss: "x"}]})
    pub!(%{headword: "よか", slug: "c", senses: [%{gloss: "いい", standard_lemma: "いい"}]})
    pub!(%{headword: "いい", slug: "d", senses: [%{gloss: "x"}]})

    assert ~w(いい よか よかいい あ) == "いい" |> Search.search() |> Enum.map(& &1.headword)
  end

  test "an exact headword comes first, so the limit never drops it" do
    for n <- 1..3, do: pub!(%{headword: "あな#{n}", slug: "あな#{n}-x"})
    pub!(%{headword: "な", reading: "な", slug: "な-x"})
    assert [%{headword: "な"}, _] = Search.search("な", limit: 2)
    assert [%{headword: "な"}, _] = Search.search("ナ", limit: 2)
  end

  test "excludes unpublished (draft) entries" do
    {:ok, _draft} =
      Dictionary.create_entry(
        %{
          headword: "ひみつ",
          slug: "ひみつ-x",
          senses: [%{gloss: "秘密"}],
          provenance: %{kind: :community, reliability: :unverified}
        },
        []
      )

    assert Search.search("ひみつ") == []
  end

  test "LIKE wildcards in the query are escaped (no match-everything)" do
    pub!(%{headword: "あ", slug: "あ-x"})
    pub!(%{headword: "い", slug: "い-x"})
    assert Search.search("%") == []
    assert Search.search("_") == []
  end

  test "respects the limit option" do
    for n <- 1..5, do: pub!(%{headword: "わや#{n}", slug: "わや#{n}-x"})
    assert length(Search.search("わや", limit: 3)) == 3
  end
end
