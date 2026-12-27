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
    assert html =~ "ことば（方言）"
  end

  test "a valid submission with nickname is published immediately and shows success", %{
    conn: conn
  } do
    setup_region()
    {:ok, lv, _html} = live(conn, ~p"/contribute")

    html =
      lv
      |> form("#contribute form", %{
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
    refute has_element?(lv, "#contribute form")
    lv |> element("#contribute-again", "もう 1 つ教える") |> render_click()
    refute has_element?(lv, "#contribute-success")
    refute has_element?(lv, "#contribute [name=headword][value]")
    assert has_element?(lv, ~s(option[value="jp.hokkaido"][selected]))
    assert has_element?(lv, ~s(#contribute [name=nickname][value="どさんこ"]))
    assert Dictionary.count_published() == 1
    assert DialectPouch.Repo.aggregate(Dictionary.Entry, :count) == 1
  end

  test "an anonymous submission says that it will be checked first", %{conn: conn} do
    setup_region()
    {:ok, lv, _html} = live(conn, ~p"/contribute?region=jp.hokkaido")

    # the region from the link is already chosen
    html = lv |> form("#contribute form", %{headword: "なまら", meaning: "とても"}) |> render_submit()

    assert html =~ "内容を確かめてから載せます"
    refute has_element?(lv, "#contribute form, #contribute-success a")
    assert has_element?(lv, "#contribute-again", "もう 1 つ教える")
    assert Dictionary.count_published() == 0
  end

  test "prefills an editable meaning with the region and ignores invalid values", %{conn: conn} do
    setup_region()
    meaning = String.duplicate("あ", 200)
    {:ok, lv, _} = live(conn, ~p"/contribute?region=jp.hokkaido&meaning=#{meaning}")
    assert has_element?(lv, ~s(#contribute [name=meaning][value="#{meaning}"]))
    assert has_element?(lv, ~s(#contribute option[value="jp.hokkaido"][selected]))

    [id] =
      lv
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#contribute form")
      |> LazyHTML.attribute("id")

    assert has_element?(lv, ~s(label[for="#{id}-region_path"]))

    assert has_element?(
             lv,
             ~s(label[for="#{id}-nickname"] + p[id="#{id}-nickname-help"] + input[aria-describedby="#{id}-nickname-help"])
           )

    for path <- ["/contribute?meaning[]=x", ~p"/contribute?meaning=#{meaning <> "い"}"] do
      {:ok, lv, _} = live(conn, path)
      refute has_element?(lv, "#contribute [name=meaning][value]")
    end
  end

  test "a region that is not text is ignored", %{conn: conn} do
    assert conn |> get("/contribute?region[a]=b") |> html_response(200) =~ "contribute-form"
  end

  test "one visitor's limit does not stop the others", %{conn: conn} do
    setup_region()
    word = %{headword: "なまら", meaning: "とても", region_path: "jp.hokkaido"}

    submit = fn conn ->
      {:ok, lv, _html} = live(conn, ~p"/contribute")
      lv |> form("#contribute form", word) |> render_submit()
    end

    for _ <- 1..5, do: assert(submit.(conn) =~ "contribute-success")
    assert submit.(conn) =~ "たくさんありがとうございます"

    # same proxy, another address behind it
    neighbor = put_req_header(conn, "x-real-ip", "neighbor-#{System.unique_integer()}")
    assert submit.(neighbor) =~ "contribute-success"
  end

  test "says so when the region already has the word, without losing what was typed", %{
    conn: conn
  } do
    setup_region()

    word = %{
      "headword" => "なまら",
      "meaning" => "とても",
      "region_path" => "jp.hokkaido",
      "nickname" => "どさんこ"
    }

    {:ok, entry} = DialectPouch.Contributions.create_submission(word, "first")
    {:ok, lv, _html} = live(conn, ~p"/contribute")
    form = &form(lv, "#contribute form", &1)

    render_change(form.(%{headword: "なまら", nickname: "どさんこ"}))
    refute has_element?(lv, "#contribute-known")

    render_change(form.(%{headword: "なまら", nickname: "どさんこ", region_path: "jp.hokkaido"}))
    assert has_element?(lv, "#contribute-known", "ちがう意味で使うときは")
    assert has_element?(lv, ~s(#contribute [name=nickname][value="どさんこ"]))

    # the same meaning is not added twice; another one is a word of its own
    render_submit(form.(word))

    assert has_element?(
             lv,
             ~s(#contribute-exists.note--info a[href="#{~p"/e/#{entry.slug}"}"]),
             "見る"
           )

    refute has_element?(lv, "#contribute-failed")
    assert has_element?(lv, ~s(#contribute [name=meaning][value="とても"]))
    other = %{word | "meaning" => "本当に"}
    assert render_submit(form.(other)) =~ "contribute-success"
    lv |> element("#contribute-again") |> render_click()
    render_submit(form.(other))
    assert has_element?(lv, "#contribute-exists.note--info a", "見る")
    assert Dictionary.count_published() == 2
  end

  test "small areas can be chosen, next to their prefecture", %{conn: conn} do
    setup_region()
    hokkaido = Regions.get_region_by_path("jp.hokkaido")

    {:ok, _} =
      Regions.create_region(%{
        name: "道南",
        level: :area,
        path: "jp.hokkaido.donan",
        parent_id: hokkaido.id
      })

    {:ok, lv, _html} = live(conn, ~p"/contribute")

    assert has_element?(
             lv,
             ~s(optgroup[label="北海道"] option[value="jp.hokkaido.donan"]),
             "北海道 道南"
           )
  end

  test "missing required fields shows the error block", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/contribute")

    html =
      lv
      |> form("#contribute form", %{headword: "x", meaning: "", region_path: ""})
      |> render_submit()

    assert html =~ "まだ書いていない所があります：意味、どこのことば"
  end
end
