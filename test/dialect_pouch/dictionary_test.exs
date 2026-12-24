defmodule DialectPouch.DictionaryTest do
  use DialectPouch.DataCase, async: true

  alias DialectPouch.Dictionary
  alias DialectPouch.Dictionary.Entry
  alias DialectPouch.Regions

  defp region!(path, name, level, parent_id \\ nil) do
    {:ok, r} =
      Regions.create_region(%{name: name, level: level, path: path, parent_id: parent_id})

    r
  end

  defp valid_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        headword: "わや",
        reading: "わや",
        senses: [%{gloss: "とても・めちゃくちゃ", standard_lemma: "とても"}],
        examples: [%{text: "部屋がわやだ", translation: "部屋がめちゃくちゃだ"}],
        provenance: %{
          kind: :community,
          reliability: :unverified,
          source_platform: "wikipedia",
          source_url: "https://ja.wikipedia.org/wiki/広島弁",
          source_license: "CC BY-SA 4.0"
        }
      },
      overrides
    )
  end

  describe "create_entry/2" do
    test "creates an entry with provenance, sense, example and region link" do
      jp = region!("jp", "日本", :country)
      hiroshima = region!("jp.hiroshima", "広島県", :prefecture, jp.id)

      assert {:ok, %Entry{} = entry} = Dictionary.create_entry(valid_attrs(), [hiroshima.id])

      loaded = Dictionary.get_by_slug_admin(entry.slug)
      assert loaded.provenance.kind == :community
      assert loaded.provenance.reliability == :unverified
      assert [%{gloss: "とても・めちゃくちゃ", standard_lemma: "とても"}] = loaded.senses
      assert [%{text: "部屋がわやだ"}] = loaded.examples
      assert [%{region: %{path: "jp.hiroshima"}}] = loaded.entry_regions
    end

    test "requires provenance (no entry without a source)" do
      attrs = valid_attrs() |> Map.delete(:provenance)
      assert {:error, changeset} = Dictionary.create_entry(attrs, [])
      assert %{provenance: [_]} = errors_on(changeset)
    end

    test "requires a headword" do
      attrs = valid_attrs(%{headword: nil})
      assert {:error, changeset} = Dictionary.create_entry(attrs, [])
      assert %{headword: [_]} = errors_on(changeset)
    end

    test "derives unique slugs for homographs (same headword)" do
      {:ok, a} = Dictionary.create_entry(valid_attrs(%{slug: "わや-hiroshima"}), [])
      {:ok, b} = Dictionary.create_entry(valid_attrs(%{slug: "わや-hiroshima"}), [])
      refute a.slug == b.slug
    end

    test "slug/1 finds the entry again, even with spaces in the word" do
      word = "いい そーぐゎち"
      {:ok, entry} = Dictionary.create_entry(valid_attrs(%{headword: word, slug: "#{word}-x"}))
      assert Dictionary.get_by_slug_admin(Dictionary.slug("#{word}-x")).id == entry.id
    end

    test "sets the normalized search field from headword and reading" do
      {:ok, entry} = Dictionary.create_entry(valid_attrs(%{headword: "ナマラ", reading: "なまら"}), [])
      assert entry.norm == "ナマラ なまら" |> String.downcase()
    end
  end

  describe "publication gate" do
    setup do
      {:ok, entry} = Dictionary.create_entry(valid_attrs(), [])
      %{entry: entry}
    end

    test "draft entries are not publicly visible", %{entry: entry} do
      assert Dictionary.get_published_by_slug(entry.slug) == nil
    end

    test "published entries become publicly visible", %{entry: entry} do
      {:ok, _} = Dictionary.publish_entry(entry)
      assert %Entry{} = Dictionary.get_published_by_slug(entry.slug)
      assert Dictionary.count_published() == 1
    end

    test "rejected entries stay non-public", %{entry: entry} do
      {:ok, rejected} = Dictionary.reject_entry(entry)
      assert rejected.status == :rejected
      assert Dictionary.get_published_by_slug(entry.slug) == nil
    end
  end

  describe "counts_by_region/0" do
    test "counts each entry once per region, areas inside their prefecture" do
      jp = region!("jp", "日本", :country)
      aomori = region!("jp.aomori", "青森県", :prefecture, jp.id)
      tsugaru = region!("jp.aomori.tsugaru", "津軽", :area, aomori.id)
      _empty = region!("jp.tokyo", "東京都", :prefecture, jp.id)

      for regions <- [[aomori.id], [aomori.id, tsugaru.id], [tsugaru.id]] do
        {:ok, _} = Dictionary.create_entry(valid_attrs(%{status: :published}), regions)
      end

      {:ok, _draft} = Dictionary.create_entry(valid_attrs(), [tsugaru.id])

      assert Dictionary.counts_by_region() ==
               %{"jp" => 3, "jp.aomori" => 3, "jp.aomori.tsugaru" => 2}
    end
  end

  describe "what visitors are shown unasked" do
    test "featured entries come from different regions and never from user posts" do
      jp = region!("jp", "日本", :country)
      a = region!("jp.hiroshima", "広島県", :prefecture, jp.id)
      b = region!("jp.okayama", "岡山県", :prefecture, jp.id)
      published = valid_attrs(%{status: :published})
      by_user = %{published | provenance: %{kind: :user, reliability: :community}}

      for id <- [a.id, a.id, b.id], do: {:ok, _} = Dictionary.create_entry(published, [id])
      {:ok, _} = Dictionary.create_entry(by_user, [jp.id])

      paths = for e <- Dictionary.list_featured(6), er <- e.entry_regions, do: er.region.path
      assert Enum.sort(paths) == ["jp.hiroshima", "jp.okayama"]
    end

    test "same meaning, in any spelling, without the entry itself" do
      entry = fn word, lemma ->
        senses = [%{gloss: lemma, standard_lemma: lemma}]
        attrs = valid_attrs(%{headword: word, senses: senses, status: :published})
        {:ok, e} = Dictionary.create_entry(attrs, [])
        e
      end

      akan = entry.("あかん", "だめ")
      entry.("まいね", "駄目")
      entry.("なまら", "とても")

      # unchecked posts do not get onto other words' pages
      by_user = %{kind: :user, reliability: :community}
      senses = [%{gloss: "だめ", standard_lemma: "だめ"}]
      attrs = %{headword: "いたずら", senses: senses, status: :published, provenance: by_user}
      {:ok, _} = Dictionary.create_entry(valid_attrs(attrs))

      assert [%{headword: "まいね"}] = Dictionary.list_same_meaning(akan)
    end
  end

  describe "reports" do
    test "three addresses send a user post back to the queue; cited entries stay" do
      user = %{kind: :user, reliability: :community}
      {:ok, post} = Dictionary.create_entry(valid_attrs(%{status: :published, provenance: user}))
      {:ok, cited} = Dictionary.create_entry(valid_attrs(%{status: :published}))

      for n <- [1, 1, 2], do: Dictionary.report_entry(post, "203.0.113.#{n}")
      assert %{reporters: [_, _]} = Dictionary.get_published_by_slug(post.slug)

      Dictionary.report_entry(post, "203.0.113.3")
      assert [%{id: id}] = Dictionary.list_pending()
      assert id == post.id

      assert_raise FunctionClauseError, fn -> Dictionary.report_entry(cited, "x") end
    end

    test "a post the curator took down stays down, whoever still has its page open" do
      user = %{kind: :user, reliability: :community}
      {:ok, post} = Dictionary.create_entry(valid_attrs(%{status: :published, provenance: user}))
      for n <- 1..2, do: Dictionary.report_entry(post, "203.0.113.#{n}")
      {:ok, _} = post.id |> Dictionary.get_entry!() |> Dictionary.reject_entry()

      Dictionary.report_entry(post, "203.0.113.3")
      assert Dictionary.get_entry!(post.id).status == :rejected
      assert Dictionary.list_pending() == []
    end
  end

  describe "lookups and region linking" do
    test "get_published_by_slug/1 returns nil for an unknown slug" do
      assert Dictionary.get_published_by_slug("does-not-exist") == nil
    end

    test "links one entry to multiple regions" do
      jp = region!("jp", "日本", :country)
      a = region!("jp.hiroshima", "広島県", :prefecture, jp.id)
      b = region!("jp.okayama", "岡山県", :prefecture, jp.id)

      {:ok, entry} = Dictionary.create_entry(valid_attrs(), [a.id, b.id])
      loaded = Dictionary.get_by_slug_admin(entry.slug)
      paths = loaded.entry_regions |> Enum.map(& &1.region.path) |> Enum.sort()
      assert paths == ["jp.hiroshima", "jp.okayama"]
    end

    test "duplicate entry+region link is rejected and rolls back" do
      jp = region!("jp", "日本", :country)
      r = region!("jp.hiroshima", "広島県", :prefecture, jp.id)
      assert {:error, _} = Dictionary.create_entry(valid_attrs(), [r.id, r.id])
      # transaction rolled back: no entry persisted
      assert DialectPouch.Repo.aggregate(Entry, :count) == 0
    end
  end
end
