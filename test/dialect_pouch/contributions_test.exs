defmodule DialectPouch.ContributionsTest do
  use DialectPouch.DataCase, async: true

  alias DialectPouch.{Contributions, Regions}
  alias DialectPouch.Dictionary.Entry

  setup do
    {:ok, jp} = Regions.create_region(%{name: "日本", level: :country, path: "jp"})

    {:ok, hok} =
      Regions.create_region(%{
        name: "北海道",
        level: :prefecture,
        path: "jp.hokkaido",
        parent_id: jp.id
      })

    %{hok: hok}
  end

  defp valid(over \\ %{}) do
    Map.merge(
      %{
        "headword" => "なまら",
        "reading" => "なまら",
        "meaning" => "とても",
        "region_path" => "jp.hokkaido",
        "example" => "なまら寒い",
        "nickname" => "どさんこ"
      },
      over
    )
  end

  test "publishes immediately when a nickname (素性) is present" do
    assert {:ok, %Entry{} = entry} = Contributions.create_submission(valid(), "k-ok")
    assert entry.status == :published

    loaded = DialectPouch.Dictionary.get_by_slug_admin(entry.slug)
    assert loaded.provenance.kind == :user
    assert loaded.provenance.observed_author == "どさんこ"
    assert [%{region: %{path: "jp.hokkaido"}}] = loaded.entry_regions
    # public right away
    assert DialectPouch.Dictionary.get_published_by_slug(entry.slug)
  end

  test "saves as :draft when anonymous (no nickname)" do
    attrs = valid(%{"nickname" => ""})
    assert {:ok, %Entry{} = entry} = Contributions.create_submission(attrs, "k-anon")
    assert entry.status == :draft
    assert DialectPouch.Dictionary.get_published_by_slug(entry.slug) == nil
  end

  test "rejects missing required fields" do
    assert {:error, :invalid, missing} =
             Contributions.create_submission(%{"headword" => "x"}, "k-missing")

    assert :meaning in missing
    assert :region_path in missing
  end

  test "is looked up by the first word of its meaning, like the cited entries" do
    attrs = valid(%{"meaning" => "とても・かなり"})
    {:ok, entry} = Contributions.create_submission(attrs, "k-lemma")
    assert [%{gloss: "とても・かなり", standard_lemma: "とても"}] = entry.senses
  end

  test "a word needs at least one letter" do
    for {word, n} <- Enum.with_index(~w(. .. ？！ 123)) do
      attrs = valid(%{"headword" => word})
      assert {:error, %Ecto.Changeset{}} = Contributions.create_submission(attrs, "k-sign-#{n}")
    end
  end

  test "rejects text too long for the page" do
    for {field, max} <- [headword: 50, reading: 50, meaning: 200, example: 200, nickname: 30] do
      attrs = valid(%{to_string(field) => String.duplicate("あ", max + 1)})
      key = "k-long-#{field}"
      assert {:error, %Ecto.Changeset{}} = Contributions.create_submission(attrs, key), "#{field}"
    end
  end

  test "rejects an unknown region path" do
    attrs = valid(%{"region_path" => "jp.nowhere"})
    assert {:error, :invalid, [:region_path]} = Contributions.create_submission(attrs, "k-region")
  end

  test "a public word is not added again for the same region and meaning" do
    {:ok, first} = Contributions.create_submission(valid(), "k-same-1")
    assert {:error, :exists, same} = Contributions.create_submission(valid(), "k-same-2")
    assert same.id == first.id

    # one that waits for a curator is nobody else's business
    draft = valid(%{"headword" => "したっけ", "nickname" => ""})
    {:ok, _} = Contributions.create_submission(draft, "k-same-3")
    assert {:ok, _} = Contributions.create_submission(draft, "k-same-4")
  end

  test "a word that only repeats its meaning is not dialect" do
    attrs = valid(%{"headword" => "とても"})
    assert {:error, :standard} = Contributions.create_submission(attrs, "k-standard")
  end

  test "asks only for words the region does not have yet" do
    assert "くすぐったい" in Contributions.questions("jp.hokkaido")

    # 「怖い」 in the list, 「こわい」 in the entry: the same word
    for {word, meaning} <- [{"もちょこい", "くすぐったい"}, {"おっかない", "こわい"}] do
      attrs = valid(%{"headword" => word, "meaning" => meaning})
      {:ok, _} = Contributions.create_submission(attrs, "k-ask-#{word}")
    end

    assert Contributions.answers?(%{senses: [%{standard_lemma: "こわい"}]}, "怖い")
    questions = Contributions.questions("jp.hokkaido")
    refute "くすぐったい" in questions
    refute "怖い" in questions
    assert "捨てる" in questions
  end

  test "rate limits after the per-window maximum" do
    key = "k-rate-#{System.unique_integer([:positive])}"

    results =
      for n <- 1..6,
          do: Contributions.create_submission(valid(%{"headword" => "なまら#{n}"}), key)

    assert Enum.count(results, &match?({:ok, _}, &1)) == 5
    assert List.last(results) == {:error, :rate_limited}
  end
end
