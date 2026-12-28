defmodule DialectPouchWeb.PageControllerTest do
  use DialectPouchWeb.ConnCase

  test "GET / shows the dialect-pouch landing with feature links", %{conn: conn} do
    conn = get(conn, ~p"/")
    body = html_response(conn, 200)
    assert body =~ "dialect-pouch"
    assert body =~ "home-link-search"
    assert body =~ "home-link-convert"
  end

  test "scripts can only come from this site", %{conn: conn} do
    [policy] = conn |> get(~p"/") |> get_resp_header("content-security-policy")
    assert policy =~ "default-src 'self'"
    refute policy =~ ~r/(script|default)-src[^;]*unsafe/
  end

  test "every public page has one h1, a description and a share image", %{conn: conn} do
    for path <- [~p"/", ~p"/search", ~p"/regions", ~p"/convert", ~p"/contribute"] do
      page = conn |> get(path) |> html_response(200) |> LazyHTML.from_document()
      count = &(page |> LazyHTML.query(&1) |> Enum.count())

      assert count.("h1") == 1, path
      assert count.(~s(meta[name="description"][content])) == 1, path
      assert count.(~s(meta[property="og:image"][content$="/og.jpg"])) == 1, path
    end
  end

  describe "使い方の見本" do
    test "every scene has a tab and a link that opens the real thing", %{conn: conn} do
      page = conn |> get(~p"/") |> html_response(200) |> LazyHTML.from_document()
      assert page |> LazyHTML.query("#howto .tab") |> Enum.count() == 4

      paths = page |> LazyHTML.query("#howto .howto__say a") |> LazyHTML.attribute("href")
      assert length(paths) == 4
      for path <- paths, do: assert(conn |> get(path) |> html_response(200))
    end

    # The words are written into the template, so they must stay true to the data.
    test "shows only words that are in the dictionary" do
      for {region, words} <- %{
            "hokkaido" => [{"なまら", "とても・かなり"}],
            "hiroshima" => [{"いぬる", "帰る"}, {"はぶてる", "すねる"}, {"ぶち", "とても"}],
            "aichi.nagoya" => [{"でら", "とても"}],
            "fukuoka.hakata" => [{"ばり", "とても"}]
          },
          {word, gloss} <- words do
        entries =
          "priv/seed_data/dialect/jp.#{region}.*json"
          |> Path.wildcard()
          |> Enum.concat(["priv/seed_data/dialect/jp.#{region}.json"])
          |> Enum.filter(&File.exists?/1)
          |> Enum.flat_map(&Jason.decode!(File.read!(&1))["entries"])

        assert Enum.any?(entries, &(&1["headword"] == word and inspect(&1) =~ gloss)),
               "#{word}（#{gloss}）が #{region} に無い"
      end
    end
  end
end
