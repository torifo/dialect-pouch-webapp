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
end
