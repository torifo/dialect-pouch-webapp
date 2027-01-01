defmodule DialectPouchWeb.EntryLiveTest do
  use DialectPouchWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias DialectPouch.Dictionary
  alias DialectPouch.Feedback

  defp pub!(overrides) do
    base = %{
      headword: "あずましい",
      reading: "あずましい",
      slug: "あずましい-tsugaru",
      senses: [%{gloss: "気持ち良い・落ち着く", standard_lemma: "気持ち良い"}],
      examples: [%{text: "あずましぃ〜", translation: "落ち着く〜"}],
      provenance: %{
        kind: :community,
        reliability: :unverified,
        source_platform: "wikipedia",
        source_url: "https://ja.wikipedia.org/wiki/津軽弁"
      }
    }

    {:ok, e} = Dictionary.create_entry(Map.merge(base, overrides), [])
    {:ok, e} = Dictionary.publish_entry(e)
    e
  end

  test "renders a published entry with meaning, example and JSON-LD", %{conn: conn} do
    e = pub!(%{})
    {:ok, lv, html} = live(conn, ~p"/e/#{e.slug}")
    refute has_element?(lv, "#entry-senses .sense__num")
    assert has_element?(lv, "#entry-reliability", "出典はありますが、正しいかは、まだ確かめていません。")

    assert html =~ "あずましい"
    assert html =~ "気持ち良い"
    assert html =~ "application/ld+json"
    assert html =~ "DefinedTerm"
    # unverified provenance must surface the badge text
    assert html =~ "真偽未確認"
  end

  test "a word taken in bulk stays out of search engines, others do not", %{conn: conn} do
    bulk = %{
      kind: :community,
      reliability: :unverified,
      source_platform: "wikipedia",
      observed_at: ~D[2026-12-25]
    }

    entry = pub!(%{provenance: bulk})
    assert html_response(get(conn, ~p"/e/#{entry.slug}"), 200) =~ ~s(content="noindex")

    entry = pub!(%{slug: "first-words"})
    refute html_response(get(conn, ~p"/e/#{entry.slug}"), 200) =~ "noindex"
  end

  test "multiple meanings are numbered", %{conn: conn} do
    entry = pub!(%{senses: [%{gloss: "とても"}, %{gloss: "かなり"}]})
    {:ok, lv, _} = live(conn, ~p"/e/#{entry.slug}")
    assert has_element?(lv, "#entry-sense-2 .sense__num", "2")
  end

  test "posted text cannot break out of the JSON-LD script tag", %{conn: conn} do
    e = pub!(%{senses: [%{gloss: "</script><script>alert(1)</script>"}]})
    {:ok, _lv, html} = live(conn, ~p"/e/#{e.slug}")

    refute html =~ "<script>alert(1)"
    assert html =~ "DefinedTerm"
  end

  test "links to its region and describes itself for search engines", %{conn: conn} do
    entry = published_entry_fixture()
    conn = get(conn, ~p"/e/#{entry.slug}")

    assert html_response(conn, 200) =~
             ~s(<meta name="description" content="「なまら」は日本の方言です。意味は「とても」。">)

    {:ok, lv, _html} = live(conn)
    assert has_element?(lv, ~s(#entry-header a[href="/r/jp"]))
  end

  test "leads on to the same meaning in other places, north to south", %{conn: conn} do
    {:ok, jp} = DialectPouch.Regions.create_region(%{name: "日本", level: :country, path: "jp"})

    [hokkaido, tsugaru_pref, okinawa] =
      for {name, path} <- [{"北海道", "hokkaido"}, {"青森県", "aomori"}, {"沖縄県", "okinawa"}] do
        attrs = %{name: name, level: :prefecture, path: "jp.#{path}", parent_id: jp.id}
        {:ok, region} = DialectPouch.Regions.create_region(attrs)
        region
      end

    word = fn headword, region ->
      senses = [%{gloss: "とても・かなり", standard_lemma: "とても"}]
      provenance = %{kind: :community, reliability: :unverified}
      attrs = %{headword: headword, senses: senses, provenance: provenance, status: :published}
      {:ok, entry} = Dictionary.create_entry(attrs, [region.id])
      entry
    end

    entry = word.("なまら", hokkaido)
    word.("でーじ", okinawa)
    word.("わや", tsugaru_pref)

    {:ok, lv, _html} = live(conn, ~p"/e/#{entry.slug}")
    list = lv |> element("#entry-same-meaning") |> render() |> LazyHTML.from_fragment()

    assert list |> LazyHTML.query(".regrid__name") |> Enum.map(&LazyHTML.text/1) == ~w(わや でーじ)
    assert LazyHTML.text(list) =~ "「とても」の、ほかの言い方"
  end

  test "the same word can be added for another region by choosing just that", %{conn: conn} do
    {:ok, jp} = DialectPouch.Regions.create_region(%{name: "日本", level: :country, path: "jp"})
    attrs = %{name: "新潟県", level: :prefecture, path: "jp.niigata", parent_id: jp.id}
    {:ok, _} = DialectPouch.Regions.create_region(attrs)
    entry = pub!(%{headword: "なまら", senses: [%{gloss: "とても・かなり", standard_lemma: "とても"}]})

    {:ok, lv, _html} = live(conn, ~p"/e/#{entry.slug}")

    lv
    |> form("#entry-same-word form", %{region_path: "jp.niigata", nickname: "えちご"})
    |> render_submit()

    assert has_element?(lv, "#entry-same-word-success")
    added = Dictionary.get_in_region("なまら", "jp.niigata")
    assert [%{gloss: "とても・かなり"}] = added.senses
    assert added.provenance.kind == :user

    # or another word for the same meaning
    assert has_element?(lv, "#entry-own-word [name=headword]")
    refute has_element?(lv, "#entry-own-word [name=meaning]")
  end

  test "only user posts can be reported", %{conn: conn} do
    cited = pub!(%{})
    posted = pub!(%{slug: "posted", provenance: %{kind: :user, reliability: :community}})

    {:ok, lv, _html} = live(conn, ~p"/e/#{cited.slug}")
    refute has_element?(lv, "#report-entry")

    {:ok, lv, html} = live(conn, ~p"/e/#{posted.slug}")
    assert html =~ "ユーザー投稿"
    assert has_element?(lv, "#entry-reliability", "使っている人から教わったことばです。")
    assert lv |> element("#report-entry") |> render_click() =~ "通報しました"
    assert %{reporters: [_]} = Dictionary.get_published_by_slug(posted.slug)

    # the report that hides the post also leads its reporter away from it
    for address <- ~w(203.0.113.8 203.0.113.9), do: Dictionary.report_entry(posted, address)
    assert Dictionary.get_published_by_slug(posted.slug) == nil
    lv |> element("#report-entry") |> render_click()
    assert_redirect(lv, ~p"/search")
  end

  test "a draft entry is not reachable (404)", %{conn: conn} do
    {:ok, draft} =
      Dictionary.create_entry(
        %{
          headword: "みっと",
          slug: "みっと-x",
          senses: [%{gloss: "秘密"}],
          provenance: %{kind: :community, reliability: :unverified}
        },
        []
      )

    assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/e/#{draft.slug}") end
  end

  test "an unknown slug raises (404)", %{conn: conn} do
    assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/e/does-not-exist") end
  end

  test "submitting a remark shows it immediately", %{conn: conn} do
    entry = published_entry_fixture()

    {:ok, lv, _html} = live(conn, ~p"/e/#{entry.slug}")

    lv
    |> form("#remark-form", %{
      "kind" => "obsolete",
      "body" => "今はあまり使いません",
      "nickname" => "どさんこ"
    })
    |> render_submit()

    assert has_element?(lv, "#remark-sent")
    refute has_element?(lv, "#entry-reliability")
    refute has_element?(lv, "#remark-body", "今はあまり使いません")
    refute has_element?(lv, ~s(#remark-nickname[value="どさんこ"]))
    refute has_element?(lv, ~s(#remark-kind option[value=obsolete][selected]))
    assert render(lv) =~ "今はあまり使いません"
    assert render(lv) =~ "どさんこ"
    assert [%{body: "今はあまり使いません"}] = Feedback.list_remarks(entry.id)
  end

  test "submitting a remark without a nickname shows an error", %{conn: conn} do
    entry = published_entry_fixture()
    {:ok, lv, _html} = live(conn, ~p"/e/#{entry.slug}")

    draft = %{"kind" => "meaning", "body" => "違う", "nickname" => "みかん"}
    lv |> form("#remark-form", draft) |> render_change()
    assert has_element?(lv, ~s(#remark-nickname[value="みかん"]))
    assert has_element?(lv, "#remark-body", "違う")
    lv |> form("#remark-form", %{draft | "nickname" => "", "body" => "意味が違う"}) |> render_submit()
    assert has_element?(lv, "#remark-error", "ニックネーム")
    assert has_element?(lv, "#remark-body", "意味が違う")
    assert has_element?(lv, "#remark-kind option[value=meaning][selected]")
    assert has_element?(lv, "#remark-form button", "声を送る")
    assert Feedback.list_remarks(entry.id) == []
  end

  defp published_entry_fixture do
    {:ok, jp} = DialectPouch.Regions.create_region(%{name: "日本", level: :country, path: "jp"})

    {:ok, entry} =
      DialectPouch.Dictionary.create_entry(
        %{
          headword: "なまら",
          slug: "なまら",
          status: :published,
          senses: [%{gloss: "とても", standard_lemma: "とても"}],
          provenance: %{kind: :manual, reliability: :verified}
        },
        [jp.id]
      )

    entry
  end
end
