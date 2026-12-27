defmodule DialectPouchWeb.AdminLive.ModerationTest do
  use DialectPouchWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias DialectPouch.{Dictionary, Regions, Feedback}

  defp draft! do
    {:ok, jp} = Regions.create_region(%{name: "日本", level: :country, path: "jp"})

    {:ok, hok} =
      Regions.create_region(%{
        name: "北海道",
        level: :prefecture,
        path: "jp.hokkaido",
        parent_id: jp.id
      })

    {:ok, e} =
      Dictionary.create_entry(
        %{
          headword: "なまら",
          slug: "なまら-hokkaido",
          senses: [%{gloss: "とても"}],
          examples: [%{text: "なまら寒い"}],
          provenance: %{kind: :user, reliability: :community, observed_author: "どさんこ"}
        },
        [hok.id]
      )

    e
  end

  describe "unauthenticated" do
    test "redirects to the admin login", %{conn: conn} do
      assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/admin/moderation")
      assert to =~ "/admins/log-in"
    end
  end

  describe "authenticated curator" do
    setup :register_and_log_in_admin

    test "shows empty state when nothing is pending", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/admin/moderation")
      assert html =~ "moderation-empty"
    end

    test "lists a pending submission and approves it (publishes)", %{conn: conn} do
      e = draft!()
      {:ok, lv, html} = live(conn, ~p"/admin/moderation")
      assert html =~ "なまら"
      # everything that would go public is shown before approving
      assert html =~ "なまら寒い"
      assert html =~ "pending-#{e.id}"

      lv |> element("#approve-#{e.id}") |> render_click()

      assert %Dictionary.Entry{status: :published} = Dictionary.get_published_by_slug(e.slug)
      refute render(lv) =~ "pending-#{e.id}"
    end

    test "duplicate approval keeps the draft and refreshes the public list", %{conn: conn} do
      draft = draft!()
      {:ok, lv, _} = live(conn, ~p"/admin/moderation")
      region = Regions.get_region_by_path("jp.hokkaido")

      {:ok, other} =
        Dictionary.create_entry(
          %{
            headword: draft.headword,
            status: :published,
            senses: [%{gloss: "とても"}],
            provenance: %{kind: :user, reliability: :community}
          },
          [region.id]
        )

      lv |> element("#approve-#{draft.id}") |> render_click()

      assert has_element?(lv, "#flash-error", "もう同じことばが載っています")
      assert has_element?(lv, "#pending-#{draft.id}")
      assert has_element?(lv, "#post-#{other.id}")
    end

    test "approval from an old page leaves a rejection intact", %{conn: conn} do
      draft = draft!()
      {:ok, lv, _} = live(conn, ~p"/admin/moderation")
      {:ok, _} = Dictionary.reject_entry(draft)

      lv |> element("#approve-#{draft.id}") |> render_click()

      assert has_element?(lv, "#flash-error", "この投稿は、ほかの画面で処理されています")
      assert has_element?(lv, "#moderation-empty")
      assert Dictionary.get_entry!(draft.id).status == :rejected
    end

    test "rejection from an old page leaves an approval intact", %{conn: conn} do
      draft = draft!()
      {:ok, lv, _} = live(conn, ~p"/admin/moderation")
      {:ok, _} = Dictionary.publish_entry(draft)

      lv |> element("#reject-#{draft.id}") |> render_click()

      assert has_element?(lv, "#flash-error", "この投稿は、ほかの画面で処理されています")
      refute has_element?(lv, "#pending-#{draft.id}")
      assert has_element?(lv, "#post-#{draft.id}")
    end

    test "area names include the prefecture", %{conn: conn} do
      {:ok, aichi} = Regions.create_region(%{name: "愛知県", level: :prefecture, path: "jp.aichi"})

      {:ok, mikawa} =
        Regions.create_region(%{
          name: "三河",
          level: :area,
          path: "jp.aichi.mikawa",
          parent_id: aichi.id
        })

      {:ok, draft} =
        Dictionary.create_entry(
          %{headword: "じゃん", provenance: %{kind: :user, reliability: :community}},
          [mikawa.id]
        )

      {:ok, lv, _} = live(conn, ~p"/admin/moderation")
      assert has_element?(lv, "#pending-#{draft.id}", "愛知県 三河")
    end

    test "rejects a submission (kept non-public)", %{conn: conn} do
      e = draft!()
      {:ok, lv, _html} = live(conn, ~p"/admin/moderation")

      lv |> element("#reject-#{e.id}") |> render_click()

      assert Dictionary.get_published_by_slug(e.slug) == nil
      assert Dictionary.get_entry!(e.id).status == :rejected
    end

    test "a public user post can be taken down", %{conn: conn} do
      {:ok, e} = Dictionary.publish_entry(draft!())
      {:ok, lv, _html} = live(conn, ~p"/admin/moderation")

      lv |> element("#withdraw-#{e.id}") |> render_click()

      assert Dictionary.get_published_by_slug(e.slug) == nil
      refute has_element?(lv, "#post-#{e.id}")
    end

    test "a post reported from three addresses waits for approval again", %{conn: conn} do
      {:ok, e} = Dictionary.publish_entry(draft!())
      e = Dictionary.get_entry!(e.id)
      for n <- 1..3, do: Dictionary.report_entry(e, "203.0.113.#{n}")

      {:ok, lv, html} = live(conn, ~p"/admin/moderation")
      assert html =~ "3 か所から通報"

      lv |> element("#approve-#{e.id}") |> render_click()
      assert %{reporters: []} = Dictionary.get_published_by_slug(e.slug)
    end

    test "lists reported remarks and can hide them", %{conn: conn} do
      entry = published_entry_with_remark_fixture()
      [remark] = Feedback.list_remarks(entry.id)
      Feedback.report_remark(remark.id, "203.0.113.1")

      {:ok, lv, html} = live(conn, ~p"/admin/moderation")
      assert html =~ "通報された声"
      assert html =~ remark.body

      lv |> element("#hide-remark-#{remark.id}") |> render_click()

      assert Feedback.list_remarks(entry.id) == []
    end
  end

  defp published_entry_with_remark_fixture do
    {:ok, jp} = DialectPouch.Regions.create_region(%{name: "日本", level: :country, path: "jp"})

    {:ok, entry} =
      DialectPouch.Dictionary.create_entry(
        %{
          headword: "なまら",
          slug: "なまら",
          status: :published,
          senses: [%{gloss: "とても", standard_lemma: "とても"}],
          provenance: %{kind: :manual, reliability: :verified}
        },
        [jp.id]
      )

    {:ok, _} =
      Feedback.create_remark(
        %{
          "entry_id" => entry.id,
          "kind" => "meaning",
          "body" => "違うと思います",
          "author_kind" => "nickname",
          "author_nickname" => "通報対象"
        },
        "mod-fix"
      )

    entry
  end
end
