defmodule DialectPouchWeb.ConvertLiveTest do
  use DialectPouchWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias DialectPouch.{Dictionary, Regions}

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

  test "mounts with word and sentence modes", %{conn: conn} do
    {:ok, _lv, html} = live(conn, ~p"/convert")
    assert html =~ "convert-tab-word"
    assert html =~ "convert-tab-sentence"
    assert html =~ "convert-word-prompt"
  end

  test "word conversion shows dialect candidates", %{conn: conn} do
    {:ok, jp} = Regions.create_region(%{name: "日本", level: :country, path: "jp"})

    {:ok, hiro} =
      Regions.create_region(%{
        name: "広島県",
        level: :prefecture,
        path: "jp.hiroshima",
        parent_id: jp.id
      })

    pub!("わや", "とても", "わや-hiroshima", [hiro.id])

    {:ok, lv, _html} = live(conn, ~p"/convert")
    html = lv |> form("#convert-word-form", %{word: "とても", region_path: ""}) |> render_change()
    assert html =~ "convert-word-list"
    assert html =~ "わや"
  end

  test "word conversion with no data shows データなし (no invention)", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/convert")
    html = lv |> form("#convert-word-form", %{word: "存在しない語", region_path: ""}) |> render_change()
    assert html =~ "convert-word-none"
    assert has_element?(lv, "#convert-word .result-status", "「存在しない語」にあたる方言は、まだ載っていません。")
    word = "存在しない語"
    assert has_element?(lv, ~s(#convert-search[href="#{~p"/search?q=#{word}"}"]), "検索で探す")

    assert has_element?(
             lv,
             ~s(#convert-teach[href="#{~p"/contribute?meaning=#{word}"}"]),
             "この意味の方言を教える"
           )

    refute has_element?(lv, "#convert-word .list-note")
  end

  test "word results reopen at the expanded limit with the original total", %{conn: conn} do
    {:ok, jp} = Regions.create_region(%{name: "日本", level: :country, path: "jp"})

    {:ok, osaka} =
      Regions.create_region(%{
        name: "大阪府",
        level: :prefecture,
        path: "jp.osaka",
        parent_id: jp.id
      })

    word = "とても"
    for i <- 1..31, do: pub!("ことば#{i}", word, "w-#{i}", [osaka.id])

    {:ok, lv, _} = live(conn, ~p"/convert")
    lv |> form("#convert-word-form", %{word: word, region_path: osaka.path}) |> render_change()
    assert_patched(lv, ~p"/convert?word=#{word}&region=jp.osaka")
    assert has_element?(lv, "#convert-word .result-status", "「とても」にあたる方言 31件")
    assert has_element?(lv, "#convert-word .list-note")
    assert has_element?(lv, "#convert-word-list li:nth-child(30)")
    refute has_element?(lv, "#convert-word-list li:nth-child(31)")
    lv |> element("#convert-more", "残り1件") |> render_click()
    url = ~p"/convert?word=#{word}&region=jp.osaka&n=60"
    assert_patched(lv, url)
    {:ok, restored, _} = live(conn, url)
    assert has_element?(restored, ~s(#convert-word-input[value="とても"]))
    assert has_element?(restored, ~s(#convert-word-region option[value="jp.osaka"][selected]))
    assert has_element?(restored, "#convert-word-list li:nth-child(31)")
    refute has_element?(restored, "#convert-more")
    restored |> form("#convert-word-form") |> render_change()
    assert has_element?(restored, "#convert-word-list li:nth-child(31)")
    restored |> form("#convert-word-form", %{word: "ふにゃもらけ"}) |> render_change()
    assert has_element?(restored, "#convert-word-none", "地域を「全国」にすると、見つかることがあります。")
  end

  test "invalid query types fall back safely and sentences are limited to 200 characters", %{
    conn: conn
  } do
    {:ok, lv, _} = live(conn, "/convert?mode[]=sentence&word[]=bad&region[]=bad&n[]=60")
    assert has_element?(lv, "#convert-word-prompt")
    render_patch(lv, "/convert?mode=sentence&text[]=bad&region=unknown")
    assert has_element?(lv, "#convert-sentence-prompt")
    sentence = String.duplicate("あ", 200)
    render_patch(lv, ~p"/convert?mode=sentence&text=#{sentence <> "末"}")
    assert has_element?(lv, "#convert-sentence-input", sentence)
    refute has_element?(lv, "#convert-sentence-input", "末")
  end

  test "sentence URL restores the input, region and alternative wording", %{conn: conn} do
    {:ok, jp} = Regions.create_region(%{name: "日本", level: :country, path: "jp"})

    {:ok, hiro} =
      Regions.create_region(%{
        name: "広島県",
        level: :prefecture,
        path: "jp.hiroshima",
        parent_id: jp.id
      })

    pub!("ぶち", "とても", "a", [hiro.id])
    pub!("わや", "とても", "b", [hiro.id])
    sentence = "とても寒い"
    {:ok, lv, _} = live(conn, ~p"/convert?mode=sentence")

    lv
    |> form("#convert-sentence-form", %{sentence: sentence, region_path: hiro.path})
    |> render_change()

    url = ~p"/convert?mode=sentence&text=#{sentence}&region=jp.hiroshima"
    assert_patched(lv, url)
    {:ok, restored, _} = live(conn, url)
    assert has_element?(restored, "#convert-sentence-input", sentence)

    assert has_element?(
             restored,
             ~s(#convert-sentence-region option[value="jp.hiroshima"][selected])
           )

    assert has_element?(restored, ~s(#convert-sentence-output ruby[title="ほかの言い方: わや"]), "ぶち")
  end

  test "sample buttons keep the region already chosen", %{conn: conn} do
    {:ok, jp} = Regions.create_region(%{name: "日本", level: :country, path: "jp"})
    prefecture = &%{name: &1, level: :prefecture, path: &2, parent_id: jp.id}
    {:ok, hiro} = Regions.create_region(prefecture.("広島県", "jp.hiroshima"))
    {:ok, hoku} = Regions.create_region(prefecture.("北海道", "jp.hokkaido"))
    pub!("ぶち", "とても", "ぶち-hiroshima", [hiro.id])
    pub!("なまら", "とても", "なまら-hokkaido", [hoku.id])

    {:ok, lv, _html} = live(conn, ~p"/convert")
    lv |> form("#convert-word-form", %{word: "", region_path: "jp.hokkaido"}) |> render_change()
    lv |> element("#convert-word-prompt button", "とても") |> render_click()

    assert has_element?(lv, "#convert-word-list", "なまら")
    refute has_element?(lv, "#convert-word-list", "ぶち")
    assert has_element?(lv, ~s(#convert-word-region option[value="jp.hokkaido"][selected]))
  end

  test "the two modes share the region, and the results follow it", %{conn: conn} do
    {:ok, jp} = Regions.create_region(%{name: "日本", level: :country, path: "jp"})
    prefecture = &%{name: &1, level: :prefecture, path: &2, parent_id: jp.id}
    {:ok, hiro} = Regions.create_region(prefecture.("広島県", "jp.hiroshima"))
    {:ok, hoku} = Regions.create_region(prefecture.("北海道", "jp.hokkaido"))
    pub!("ぶち", "とても", "ぶち-hiroshima", [hiro.id])
    pub!("なまら", "とても", "なまら-hokkaido", [hoku.id])

    {:ok, lv, _html} = live(conn, ~p"/convert")
    lv |> form("#convert-word-form", %{word: "とても", region_path: ""}) |> render_change()
    lv |> element("#convert-tab-sentence") |> render_click()
    lv |> form("#convert-sentence-form", %{region_path: "jp.hokkaido"}) |> render_change()
    lv |> element("#convert-tab-word") |> render_click()

    assert has_element?(lv, "#convert-word-list", "なまら")
    refute has_element?(lv, "#convert-word-list", "ぶち")
  end

  test "a sentence is shown once per region, or for the chosen prefecture only", %{conn: conn} do
    {:ok, jp} = Regions.create_region(%{name: "日本", level: :country, path: "jp"})
    region = &%{name: &1, level: &2, path: &3, parent_id: &4}
    {:ok, hoku} = Regions.create_region(region.("北海道", :prefecture, "jp.hokkaido", jp.id))
    {:ok, aomori} = Regions.create_region(region.("青森県", :prefecture, "jp.aomori", jp.id))
    {:ok, tsugaru} = Regions.create_region(region.("津軽", :area, "jp.aomori.tsugaru", aomori.id))
    pub!("わや", "とても", "わや-tsugaru", [tsugaru.id])
    pub!("なまら", "とても", "なまら-hokkaido", [hoku.id])

    {:ok, lv, _html} = live(conn, ~p"/convert")
    lv |> element("#convert-tab-sentence") |> render_click()

    lines = fn params ->
      lv
      |> form("#convert-sentence-form", params)
      |> render_change()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query(".convert-out")
      |> Enum.map(&LazyHTML.text/1)
    end

    # 北から南へ。文はそのままで、ルビ（もとの標準語）は語のすぐ後に続く
    assert lines.(%{sentence: "今日は\nとても寒い"}) ==
             ["今日は\nなまらとても寒い", "今日は\nわやとても寒い"]

    assert lines.(%{sentence: "とても寒い", region_path: "jp.aomori"}) == ["わやとても寒い"]
    assert has_element?(lv, "#convert-sentence-output", "青森県 津軽")

    # 区切りが短い文だけ「、」で折る。長いと、方言だけが 1 行に取り残される
    assert has_element?(lv, ".convert-out--clauses")
    lines.(%{sentence: "とても寒いので今日は早く家に帰ろう"})
    refute has_element?(lv, ".convert-out--clauses")

    assert lines.(%{sentence: "なにもない"}) == []
    assert render(lv) =~ "置きかえられることばがありませんでした"
  end
end
