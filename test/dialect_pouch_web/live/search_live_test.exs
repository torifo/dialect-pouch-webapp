defmodule DialectPouchWeb.SearchLiveTest do
  use DialectPouchWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias DialectPouch.Dictionary

  defp pub!(overrides) do
    base = %{
      headword: "X",
      senses: [%{gloss: "意味", standard_lemma: "意味"}],
      provenance: %{kind: :community, reliability: :unverified}
    }

    {:ok, e} = Dictionary.create_entry(Map.merge(base, overrides), [])
    {:ok, e} = Dictionary.publish_entry(e)
    e
  end

  test "SSR renders matching results for ?q=", %{conn: conn} do
    pub!(%{headword: "わや", slug: "わや-hiroshima", senses: [%{gloss: "めちゃくちゃ"}]})

    {:ok, _lv, html} = live(conn, ~p"/search?q=わや")
    assert html =~ "わや"
    assert html =~ "search-result-list"
  end

  test "exactly 50 results are complete, a 51st result enables expansion", %{conn: conn} do
    for i <- 1..50, do: pub!(%{headword: "ことば#{i}", slug: "w-#{i}"})
    q = "ことば"
    {:ok, lv, _} = live(conn, ~p"/search?q=#{q}")
    assert has_element?(lv, "#search-status", "50件見つかりました")
    refute has_element?(lv, "#search-more")
    assert has_element?(lv, "#search-results .list-note")
    refute has_element?(lv, "#search-result-list .badge--unverified")

    pub!(%{
      headword: "ことば追加",
      slug: "extra",
      senses: [%{gloss: "ことばを足すこと"}],
      provenance: %{kind: :manual, reliability: :verified}
    })

    render_patch(lv, ~p"/search?q=#{q}&n=99999999999")
    assert has_element?(lv, "#search-status", "はじめの50件を出しています。ことばを足すと絞れます。")
    refute has_element?(lv, "#search-result-list li:nth-child(51)")
    lv |> form("#search-teach form", %{meaning: "書きかけ"}) |> render_change()
    lv |> element("#search-more") |> render_click()
    assert_patched(lv, ~p"/search?q=#{q}&n=100")
    assert has_element?(lv, ~s(#search-teach [name=meaning][value="書きかけ"]))
    assert has_element?(lv, "#search-status", "51件見つかりました")
    assert has_element?(lv, "#entry-extra .badge--verified")
    lv |> form("#search-form") |> render_change()
    assert has_element?(lv, "#search-result-list li:nth-child(51)")
    refute has_element?(lv, "#search-more")
    lv |> form("#search-form", %{q: "追加"}) |> render_change()
    assert_patched(lv, ~p"/search?q=#{"追加"}")
  end

  test "blank query shows the input prompt", %{conn: conn} do
    {:ok, _lv, html} = live(conn, ~p"/search")
    assert html =~ "search-empty-prompt"
  end

  test "no matches shows the no-results state", %{conn: conn} do
    {:ok, _lv, html} = live(conn, ~p"/search?q=存在しない語xyz")
    assert html =~ "search-no-results"
  end

  test "a region's name leads to its page", %{conn: conn} do
    {:ok, jp} = DialectPouch.Regions.create_region(%{name: "日本", level: :country, path: "jp"})
    attrs = %{name: "大阪府", level: :prefecture, path: "jp.osaka", parent_id: jp.id}
    {:ok, _} = DialectPouch.Regions.create_region(attrs)

    {:ok, lv, _html} = live(conn, ~p"/search?q=大阪弁")
    assert has_element?(lv, ~s(#search-regions a[href="/r/jp.osaka"]), "大阪府")
  end

  test "a query that is not text is treated as blank", %{conn: conn} do
    assert conn |> get("/search?q[a]=b") |> html_response(200) =~ "search-empty-prompt"
  end

  describe "asking for the word someone searched for" do
    test "a word that is not here comes filled in, a standard word as the meaning", %{conn: conn} do
      pub!(%{
        headword: "なまら",
        slug: "a",
        senses: [%{gloss: "とてもかわいい", standard_lemma: "とてもかわいい"}]
      })

      {:ok, lv, _html} = live(conn, ~p"/search?q=ふにゃもらけ")
      assert has_element?(lv, ~s(#search-teach input[name="headword"][value="ふにゃもらけ"]))

      {:ok, lv, _html} = live(conn, ~p"/search?q=とても")
      assert has_element?(lv, "#search-teach .teach__title", "「とても」を、あなたの地域では何と言いますか？")
      refute has_element?(lv, ~s(#search-teach input[name="meaning"]))
    end

    test "a word taught here turns up in the results at once", %{conn: conn} do
      {:ok, jp} = DialectPouch.Regions.create_region(%{name: "日本", level: :country, path: "jp"})
      attrs = %{name: "岐阜県", level: :prefecture, path: "jp.gifu", parent_id: jp.id}
      {:ok, _} = DialectPouch.Regions.create_region(attrs)

      {:ok, lv, _html} = live(conn, ~p"/search?q=ふにゃもらけ")
      word = %{meaning: "ためし", region_path: "jp.gifu", nickname: "ひだっこ"}
      lv |> form("#search-teach form", word) |> render_submit()

      assert has_element?(lv, "#search-result-list .entry", "ふにゃもらけ")
      assert has_element?(lv, "#search-teach .note--ok", "載せました")
      refute has_element?(lv, "#search-results .list-note")
      refute has_element?(lv, "#search-teach form")
    end

    test "nothing is asked when the word is here", %{conn: conn} do
      pub!(%{headword: "なまら", slug: "a"})
      {:ok, lv, _html} = live(conn, ~p"/search?q=ナマラ")
      refute has_element?(lv, "#search-teach")
    end

    test "searches that are no single word start with an empty form", %{conn: conn} do
      for q <- ["ふにゃ もらけ", String.duplicate("あ", 60)] do
        {:ok, lv, _html} = live(conn, ~p"/search?#{%{q: q}}")
        assert has_element?(lv, ~s|#search-teach input[name="headword"]:not([value])|)
      end
    end
  end

  test "typing in the form updates results live", %{conn: conn} do
    pub!(%{headword: "なまら", slug: "なまら-hokkaido", senses: [%{gloss: "とても"}]})

    {:ok, lv, _html} = live(conn, ~p"/search")
    lv |> form("#search-form", %{q: "なまら"}) |> render_change()
    assert has_element?(lv, "#search-result-list .entry", "なまら")
    assert_patched(lv, ~p"/search?#{%{q: "なまら"}}")
  end
end
