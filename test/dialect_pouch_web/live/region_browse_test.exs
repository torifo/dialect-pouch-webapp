defmodule DialectPouchWeb.RegionBrowseTest do
  use DialectPouchWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias DialectPouch.{Dictionary, Regions}

  defp region!(path, name, level, parent_id \\ nil) do
    {:ok, r} =
      Regions.create_region(%{name: name, level: level, path: path, parent_id: parent_id})

    r
  end

  defp pub!(headword, slug, region_ids) do
    {:ok, e} =
      Dictionary.create_entry(
        %{
          headword: headword,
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

      # everything is in 津軽: choosing it would narrow nothing
      {:ok, _lv, html} = live(conn, ~p"/r/jp.aomori")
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

      # what was typed belongs to the question that is left behind
      typed = %{headword: "なまら", reading: "なまら", example: "なまら寒い", nickname: "ひだっこ"}
      lv |> form("#region-add form", typed) |> render_change()
      lv |> element("#region-next-question") |> render_click()
      assert asked.(first)
      assert has_element?(lv, ~s(#region-add-nickname[value="ひだっこ"]))

      for name <- ~w(headword reading example),
          do: refute(has_element?(lv, "#region-add-#{name}[value]"))

      # the page knows the meaning and the region
      refute has_element?(lv, "#region-teach [name=meaning], #region-teach [name=region_path]")

      lv
      |> form("#region-add form", %{headword: "ほげる", nickname: "ひだっこ"})
      |> render_submit()

      assert has_element?(lv, "#region-add-success", "「ほげる」を見る")
      assert has_element?(lv, "#region-entries-list .entry", "ほげる")
      assert asked.(second)

      entry = Dictionary.get_in_region("ほげる", "jp.gifu.hida")
      assert [%{gloss: ^first}] = entry.senses
    end

    test "other words can be taught as well", %{conn: conn} do
      jp = region!("jp", "日本", :country)
      _hiro = region!("jp.hiroshima", "広島県", :prefecture, jp.id)
      {:ok, lv, _html} = live(conn, ~p"/r/jp.hiroshima")

      lv |> element("#region-next-question") |> render_click()
      lv |> element("#region-switch-form") |> render_click()
      assert has_element?(lv, "#region-teach [name=meaning]")

      lv
      |> form("#region-add form", %{headword: "ぶち", meaning: "とても", nickname: "ひろしま"})
      |> render_submit()

      assert has_element?(lv, "#region-entries-list .entry", "ぶち")
    end

    test "long lists open step by step", %{conn: conn} do
      jp = region!("jp", "日本", :country)
      hiro = region!("jp.hiroshima", "広島県", :prefecture, jp.id)
      for n <- 1..201, do: pub!("ことば#{n}", "w-#{n}", [hiro.id])

      {:ok, lv, _html} = live(conn, ~p"/r/jp.hiroshima")
      assert has_element?(lv, "#region-more", "残り1件")
      html = lv |> element("#region-more") |> render_click()
      assert length(String.split(html, ~s(class="entry"))) == 202
      refute has_element?(lv, "#region-more")
    end

    test "unknown region path returns 404", %{conn: conn} do
      assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/r/jp.nowhere") end
    end
  end
end
