defmodule DialectPouchWeb.SitemapControllerTest do
  use DialectPouchWeb.ConnCase, async: true

  alias DialectPouch.{Dictionary, Regions}

  test "accepts clients requesting only application/xml", %{conn: conn} do
    conn = conn |> put_req_header("accept", "application/xml") |> get(~p"/sitemap.xml")
    assert response_content_type(conn, :xml) =~ "application/xml"
    assert response(conn, 200) =~ "<urlset"
  end

  test "GET /sitemap.xml lists static pages, regions and published entries", %{conn: conn} do
    {:ok, jp} = Regions.create_region(%{name: "日本", level: :country, path: "jp"})

    {:ok, hok} =
      Regions.create_region(%{
        name: "北海道",
        level: :prefecture,
        path: "jp.hokkaido",
        parent_id: jp.id
      })

    {:ok, aomori} =
      Regions.create_region(%{
        name: "青森県",
        level: :prefecture,
        path: "jp.aomori",
        parent_id: jp.id
      })

    {:ok, _empty} =
      Regions.create_region(%{
        name: "東京都",
        level: :prefecture,
        path: "jp.tokyo",
        parent_id: jp.id
      })

    add = fn slug, region, provenance ->
      {:ok, e} =
        Dictionary.create_entry(
          %{
            headword: slug,
            slug: slug,
            senses: [%{gloss: "とても"}],
            provenance: Enum.into(provenance, %{kind: :community, reliability: :unverified})
          },
          [region.id]
        )

      {:ok, _} = Dictionary.publish_entry(e)
    end

    for n <- 1..10, do: add.("namara#{n}", hok, %{})
    add.("only-one", aomori, %{})
    bulk = %{source_platform: "wikipedia", observed_at: ~D[2026-12-25]}
    add.("bulk", hok, bulk)
    add.("bulk-confirmed", hok, Map.put(bulk, :reliability, :verified))

    conn = get(conn, ~p"/sitemap.xml")

    assert response_content_type(conn, :xml)
    body = response(conn, 200)
    assert body =~ "<urlset"
    assert body =~ "/search"
    assert body =~ "/r/jp.hokkaido"
    # nothing to read there yet
    refute body =~ "/r/jp.tokyo"
    # too few words to be worth a visit
    refute body =~ "/r/jp.aomori"
    assert body =~ "/e/namara1<"
    # taken in bulk from Wikipedia: left out until someone confirms it
    refute body =~ "/e/bulk<"
    assert body =~ "/e/bulk-confirmed<"
  end
end
