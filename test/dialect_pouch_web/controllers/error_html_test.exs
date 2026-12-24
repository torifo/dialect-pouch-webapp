defmodule DialectPouchWeb.ErrorHTMLTest do
  use DialectPouchWeb.ConnCase, async: true

  # Bring render_to_string/4 for testing custom views
  import Phoenix.Template, only: [render_to_string: 4]

  test "404.html says the page is missing and offers ways to search again" do
    html = render_to_string(DialectPouchWeb.ErrorHTML, "404", "html", [])
    assert html =~ "見つかりません"
    assert html =~ ~s(href="/search")
    assert html =~ ~s(href="/regions")
  end

  test "500.html says it is our fault and links home" do
    html = render_to_string(DialectPouchWeb.ErrorHTML, "500", "html", [])
    assert html =~ "うまく表示できませんでした"
    assert html =~ "ホームへ戻る"
  end

  test "other statuses fall back to plain text" do
    assert render_to_string(DialectPouchWeb.ErrorHTML, "403", "html", []) == "Forbidden"
  end
end
