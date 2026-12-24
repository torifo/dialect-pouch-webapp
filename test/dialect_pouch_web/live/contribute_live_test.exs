defmodule DialectPouchWeb.ContributeLiveTest do
  use DialectPouchWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias DialectPouch.{Dictionary, Regions}

  defp setup_region do
    {:ok, jp} = Regions.create_region(%{name: "日本", level: :country, path: "jp"})

    {:ok, _hok} =
      Regions.create_region(%{
        name: "北海道",
        level: :prefecture,
        path: "jp.hokkaido",
        parent_id: jp.id
      })

    :ok
  end

  test "renders the contribution form", %{conn: conn} do
    {:ok, _lv, html} = live(conn, ~p"/contribute")
    assert html =~ "contribute-form"
    assert html =~ "見出し語"
  end

  test "a valid submission with nickname is published immediately and shows success", %{
    conn: conn
  } do
    setup_region()
    {:ok, lv, _html} = live(conn, ~p"/contribute")

    html =
      lv
      |> form("#contribute-form", %{
        headword: "なまら",
        reading: "なまら",
        meaning: "とても",
        region_path: "jp.hokkaido",
        example: "なまら寒い",
        nickname: "どさんこ"
      })
      |> render_submit()

    assert html =~ "contribute-success"
    # the poster can go and see it, and add another word from the same place
    assert has_element?(lv, ~s(#contribute-success a), "「なまら」を見る")
    assert has_element?(lv, ~s(option[value="jp.hokkaido"][selected]))
    assert has_element?(lv, ~s(#c-nickname[value="どさんこ"]))
    assert Dictionary.count_published() == 1
    assert DialectPouch.Repo.aggregate(Dictionary.Entry, :count) == 1
  end

  test "an anonymous submission says that it will be checked first", %{conn: conn} do
    setup_region()
    {:ok, lv, _html} = live(conn, ~p"/contribute?region=jp.hokkaido")

    # the region from the link is already chosen
    html = lv |> form("#contribute-form", %{headword: "なまら", meaning: "とても"}) |> render_submit()

    assert html =~ "確認のうえ公開します"
    assert Dictionary.count_published() == 0
  end

  test "one visitor's limit does not stop the others", %{conn: conn} do
    setup_region()
    word = %{headword: "なまら", meaning: "とても", region_path: "jp.hokkaido"}

    submit = fn conn ->
      {:ok, lv, _html} = live(conn, ~p"/contribute")
      lv |> form("#contribute-form", word) |> render_submit()
    end

    for _ <- 1..5, do: assert(submit.(conn) =~ "contribute-success")
    assert submit.(conn) =~ "短時間に投稿が多すぎます"

    # same proxy, another address behind it
    neighbor = put_req_header(conn, "x-real-ip", "neighbor-#{System.unique_integer()}")
    assert submit.(neighbor) =~ "contribute-success"
  end

  test "missing required fields shows the error block", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/contribute")

    html =
      lv
      |> form("#contribute-form", %{headword: "x", meaning: "", region_path: ""})
      |> render_submit()

    assert html =~ "contribute-errors"
  end
end
