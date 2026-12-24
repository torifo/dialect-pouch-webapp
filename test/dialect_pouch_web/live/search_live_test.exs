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

  test "typing in the form updates results live", %{conn: conn} do
    pub!(%{headword: "なまら", slug: "なまら-hokkaido", senses: [%{gloss: "とても"}]})

    {:ok, lv, _html} = live(conn, ~p"/search")
    lv |> form("#search-form", %{q: "なまら"}) |> render_change()
    assert has_element?(lv, "#search-result-list .entry", "なまら")
    assert_patched(lv, ~p"/search?#{%{q: "なまら"}}")
  end
end
