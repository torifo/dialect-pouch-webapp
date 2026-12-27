defmodule DialectPouchWeb.RegionBrowseTest do
  use DialectPouchWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias DialectPouch.{Dictionary, Regions}

  defp region!(path, name, level, parent_id \\ nil) do
    {:ok, r} =
      Regions.create_region(%{name: name, level: level, path: path, parent_id: parent_id})

    r
  end

  defp pub!(headword, slug, region_ids, reading \\ nil) do
    {:ok, e} =
      Dictionary.create_entry(
        %{
          headword: headword,
          reading: reading,
          slug: slug,
          senses: [%{gloss: "意味"}],
          provenance: %{kind: :community, reliability: :unverified}
        },
        region_ids
      )

    {:ok, e} = Dictionary.publish_entry(e)
    e
  end

  describe "/regions index" do
    test "lists prefectures that have data, with links", %{conn: conn} do
      jp = region!("jp", "日本", :country)
      hiro = region!("jp.hiroshima", "広島県", :prefecture, jp.id)
      _empty = region!("jp.kyoto", "京都府", :prefecture, jp.id)
      pub!("わや", "わや-hiroshima", [hiro.id])

      {:ok, _lv, html} = live(conn, ~p"/regions")
      assert html =~ "region-index-list"
      assert html =~ "広島県"
      assert html =~ "/r/jp.hiroshima"
      # prefecture with no data is not listed
      refute html =~ "京都府"
    end

    test "shows empty state when no region has data", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/regions")
      assert html =~ "region-index-empty"
    end
  end

  describe "/r/:region_path" do
    test "shows a prefecture with its entries", %{conn: conn} do
      jp = region!("jp", "日本", :country)
      hiro = region!("jp.hiroshima", "広島県", :prefecture, jp.id)
      pub!("ぶち", "ぶち-hiroshima", [hiro.id])

      {:ok, _lv, html} = live(conn, ~p"/r/jp.hiroshima")
      assert html =~ "region-header"
      assert html =~ "広島県"
      assert html =~ "ぶち"
    end

    test "offers drilldown to child regions that have data", %{conn: conn} do
      jp = region!("jp", "日本", :country)
      aomori = region!("jp.aomori", "青森県", :prefecture, jp.id)
      tsugaru = region!("jp.aomori.tsugaru", "津軽", :area, aomori.id)
      pub!("あずましい", "あずましい-tsugaru", [tsugaru.id])

      {:ok, area, _} = live(conn, ~p"/r/jp.aomori.tsugaru")
      refute has_element?(area, "#region-entries-list .entry__region")

      # everything is in 津軽: choosing it would narrow nothing
      {:ok, lv, html} = live(conn, ~p"/r/jp.aomori")
      assert has_element?(lv, "#region-entries-list .entry__region", "津軽")
      refute has_element?(lv, "#region-entries-list .entry__region", "青森県")
      refute has_element?(lv, "#region-entries-list .badge--unverified")
      assert has_element?(lv, "#region-entries .list-note")
      refute html =~ "region-drilldown"
      # subtree includes the area entry
      assert html =~ "あずましい"

      pub!("なんぶ", "なんぶ-aomori", [aomori.id])
      {:ok, _lv, html} = live(conn, ~p"/r/jp.aomori")
      assert html =~ "region-drilldown"
      assert html =~ "/r/jp.aomori.tsugaru"
    end

    test "hides drilldown when no child region has data", %{conn: conn} do
      jp = region!("jp", "日本", :country)
      hiro = region!("jp.hiroshima", "広島県", :prefecture, jp.id)
      pub!("ぶち", "ぶち-hiroshima", [hiro.id])

      {:ok, _lv, html} = live(conn, ~p"/r/jp.hiroshima")
      refute html =~ "region-drilldown"
    end

    test "shows empty state for a region without entries", %{conn: conn} do
      jp = region!("jp", "日本", :country)
      _kyoto = region!("jp.kyoto", "京都府", :prefecture, jp.id)

      {:ok, _lv, html} = live(conn, ~p"/r/jp.kyoto")
      assert html =~ "region-entries-empty"
    end

    test "asks for one word at a time, and shows the answer at once", %{conn: conn} do
      jp = region!("jp", "日本", :country)
      gifu = region!("jp.gifu", "岐阜県", :prefecture, jp.id)
      _hida = region!("jp.gifu.hida", "飛騨", :area, gifu.id)

      {:ok, lv, _html} = live(conn, ~p"/r/jp.gifu.hida")
      [skipped, first, second | _] = DialectPouch.Contributions.questions("jp.gifu.hida")
      asked = &has_element?(lv, "#region-teach .teach__title", "「#{&1}」を、飛騨では何と言いますか？")
      assert asked.(skipped)

      ids = fn view ->
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#region-add form [name]")
        |> LazyHTML.attribute("id")
      end

      original_ids = ids.(lv)
      assert length(original_ids) == 4

      # what was typed belongs to the question that is left behind
      typed = %{headword: "なまら", reading: "なまら", example: "なまら寒い", nickname: "ひだっこ"}
      lv |> form("#region-add form", typed) |> render_change()
      lv |> element("#region-next-question") |> render_click()
      assert asked.(first)
      url = ~p"/r/jp.gifu.hida?ask=#{first}"
      assert_patched(lv, url)
      {:ok, restored, _} = live(conn, url)
      assert has_element?(restored, "#region-teach .teach__title", "「#{first}」")
      assert ids.(lv) == ids.(restored)
      assert MapSet.disjoint?(MapSet.new(original_ids), MapSet.new(ids.(lv)))
      assert has_element?(lv, ~s(#region-add [name=nickname][value="ひだっこ"]))
      assert has_element?(lv, ~s(#region-add [name=headword][placeholder="地元での言い方"]))

      for name <- ~w(headword reading example),
          do: refute(has_element?(lv, "#region-add [name=#{name}][value]"))

      # the page knows the meaning and the region
      refute has_element?(lv, "#region-teach [name=meaning], #region-teach [name=region_path]")

      lv
      |> form("#region-add form", %{headword: "ほげる", nickname: "ひだっこ"})
      |> render_submit()

      assert has_element?(lv, "#region-add-success", "「ほげる」を見る")
      assert has_element?(lv, "#region-entries-list .entry", "ほげる")
      # the thanks stand under the question they are for
      assert asked.(first)
      refute has_element?(lv, "#region-add form")
      refute has_element?(lv, "#region-entries .list-note")
      assert has_element?(lv, "#region-entries-list .badge--user")
      lv |> element("#region-add-again", "次の質問に答える") |> render_click()
      assert_patched(lv, ~p"/r/jp.gifu.hida?ask=#{second}")
      assert asked.(second)
      assert has_element?(lv, ~s(#region-add [name=nickname][value="ひだっこ"]))

      {:ok, answered, _} = live(conn, url)
      assert has_element?(answered, "#region-teach .teach__title", "「#{skipped}」")

      entry = Dictionary.get_in_region("ほげる", "jp.gifu.hida")
      assert [%{gloss: ^first}] = entry.senses
    end

    test "an anonymous answer leads to the next question without publishing", %{conn: conn} do
      jp = region!("jp", "日本", :country)
      hiro = region!("jp.hiroshima", "広島県", :prefecture, jp.id)
      [first, second | _] = DialectPouch.Contributions.questions(hiro.path)
      {:ok, lv, _} = live(conn, ~p"/r/jp.hiroshima?ask=#{first}")
      lv |> form("#region-add form", %{headword: "ぶち"}) |> render_submit()
      assert has_element?(lv, "#region-teach .teach__title", "「#{first}」")
      refute has_element?(lv, "#region-add form")
      lv |> element("#region-add-again", "次の質問に答える") |> render_click()
      assert has_element?(lv, "#region-teach .teach__title", "「#{second}」")
      assert has_element?(lv, "#region-add form")
      assert has_element?(lv, "#region-entries-empty")
      assert Dictionary.count_published() == 0
    end

    test "other words can be taught as well", %{conn: conn} do
      jp = region!("jp", "日本", :country)
      _hiro = region!("jp.hiroshima", "広島県", :prefecture, jp.id)
      {:ok, lv, _html} = live(conn, ~p"/r/jp.hiroshima")

      lv |> element("#region-next-question") |> render_click()
      lv |> element("#region-switch-form") |> render_click()
      assert has_element?(lv, "#region-teach [name=meaning]")

      # back to the question that was left, not to the first one
      [_, second | _] = DialectPouch.Contributions.questions("jp.hiroshima")
      lv |> element("#region-switch-form") |> render_click()
      assert has_element?(lv, "#region-teach .teach__title", "「#{second}」")
      lv |> element("#region-switch-form") |> render_click()
      assert_patched(lv, ~p"/r/jp.hiroshima?ask=free")
      {:ok, restored, _} = live(conn, ~p"/r/jp.hiroshima?ask=free")
      assert has_element?(restored, "#region-teach [name=meaning]")

      lv
      |> form("#region-add form", %{headword: "ぶち", meaning: "とても", nickname: "ひろしま"})
      |> render_submit()

      assert has_element?(lv, "#region-entries-list .entry", "ぶち")
    end

    test "only populated rows appear above 50, with limits scoped to the selected row", %{
      conn: conn
    } do
      jp = region!("jp", "日本", :country)
      hiro = region!("jp.hiroshima", "広島県", :prefecture, jp.id)
      for n <- 1..50, do: pub!("ことば#{n}", "w-#{n}", [hiro.id])

      {:ok, short, _} = live(conn, ~p"/r/jp.hiroshima?row=か")
      refute has_element?(short, "#region-rows")
      refute has_element?(short, "#region-more")

      pub!("漢字", "ga", [hiro.id, jp.id], "ガヤ")

      for {word, slug} <- [{"ぱん", "pa"}, {"ッと", "tsu"}, {"ヴァ", "vu"}, {"んだ", "n"}, {"熊", "other"}],
          do: pub!(word, slug, [hiro.id])

      {:ok, lv, _} = live(conn, "/r/jp.hiroshima?ask=free&row[]=か&n[]=100")
      assert has_element?(lv, "#region-row-all[aria-current]")
      assert has_element?(lv, "#region-more", "残り6件")
      assert has_element?(lv, "#region-entries-list li:nth-child(50)")
      refute has_element?(lv, "#region-entries-list li:nth-child(51)")
      refute has_element?(lv, "#region-row-さ")
      lv |> element("#region-row-か") |> render_click()
      assert has_element?(lv, "#region-row-か[aria-current]")
      assert has_element?(lv, "#region-row-count", "か行 51件")
      assert has_element?(lv, "#region-entries-list li:first-child #entry-ga")
      assert has_element?(lv, "#region-more", "残り1件")
      lv |> element("#region-more") |> render_click()
      url = ~p"/r/jp.hiroshima?ask=free&row=#{"か"}&n=100"
      assert_patched(lv, url)
      {:ok, restored, _} = live(conn, url)
      assert has_element?(restored, "#region-entries-list li:nth-child(51)")
      refute has_element?(restored, "#region-more")
      assert has_element?(restored, "#region-add [name=meaning]")

      for {row, slug} <- [{"あ", "vu"}, {"た", "tsu"}, {"は", "pa"}, {"わ", "n"}, {"その他", "other"}] do
        lv |> element("#region-row-#{row}") |> render_click()
        assert has_element?(lv, "#entry-#{slug}")
        refute has_element?(lv, "#region-entries-list li:nth-child(2)")
      end

      render_patch(lv, "/r/jp.hiroshima?ask[]=free&row=unknown&n=999999999999999")
      assert has_element?(lv, "#region-more", "残り6件")
      assert has_element?(lv, "#region-row-all[aria-current]")
      refute has_element?(lv, "#region-add [name=meaning]")
      assert Dictionary.count_by_row("jp")["か"] == 51
    end

    test "unknown region path returns 404", %{conn: conn} do
      assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/r/jp.nowhere") end
    end
  end
end
