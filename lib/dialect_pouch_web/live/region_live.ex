defmodule DialectPouchWeb.RegionLive do
  use DialectPouchWeb, :live_view

  alias DialectPouch.Regions
  alias DialectPouch.Dictionary
  alias DialectPouchWeb.MapData

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(%{"region_path" => path}, _uri, socket) do
    region = Regions.get_region_by_path(path)

    if is_nil(region) do
      raise Ecto.NoResultsError, queryable: DialectPouch.Regions.Region
    end

    entries = Dictionary.list_published_in_subtree(path)
    counts = Dictionary.counts_by_region()
    # The list is capped, so its length is not the total for 日本 as a whole.
    total = Map.get(counts, path, 0)

    # A child that holds everything here narrows nothing (青森県 → 津軽).
    children_with_counts =
      for child <- region |> Regions.children() |> MapData.north_to_south(),
          count = counts[child.path],
          count < total,
          do: {child, count}

    breadcrumbs = build_breadcrumbs(path)

    {:noreply,
     socket
     |> assign(:region, region)
     |> assign(:entries, entries)
     |> assign(:total, total)
     |> assign(:children_with_counts, children_with_counts)
     |> assign(:breadcrumbs, breadcrumbs)
     |> assign(:page_title, "#{region.name}の方言")
     |> assign(:page_description, "#{region.name}の方言を、意味と出典つきで紹介しています（#{total}件）。")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      current_scope={@current_scope}
      active_tab={:regions}
      back={~p"/regions"}
    >
      <div
        id="region-page"
        data-region-path={@region.path}
        data-region-level={@region.level}
        class="wrap wrap-narrow page"
      >
        <nav id="region-breadcrumb" aria-label="いまいる所" class="crumbs pc-only">
          <.link navigate={~p"/regions"}>地域一覧</.link>
          <%= for {name, path} <- @breadcrumbs do %>
            <.icon name="hero-chevron-right" class="size-4" />
            <.link navigate={~p"/r/#{path}"}>{name}</.link>
          <% end %>
          <.icon name="hero-chevron-right" class="size-4" />
          <span aria-current="page">{@region.name}</span>
        </nav>

        <div id="region-header" class="region-hero">
          <h1 class="page-title">{@region.name}の方言</h1>
          <p class="region-hero__badge"><strong>{@total}</strong>件</p>
        </div>

        <%!-- ドリルダウン: データのある子地域がある場合のみ表示 --%>
        <section
          :if={@children_with_counts != []}
          id="region-drilldown"
          aria-labelledby="region-drilldown-title"
          class="area"
        >
          <h2 id="region-drilldown-title" class="dsec__label">エリアで絞り込む</h2>
          <div class="regrid">
            <.link
              :for={{child, count} <- @children_with_counts}
              navigate={~p"/r/#{child.path}"}
              id={"region-child-#{child.path}"}
              data-region-path={child.path}
              class="regrid__item"
            >
              <span class="regrid__name">{child.name}</span>
              <span class="regrid__count">{count}件</span>
            </.link>
          </div>
        </section>

        <section id="region-entries" aria-label="この地域の方言">
          <p :if={@entries == []} id="region-entries-empty" class="empty">
            この地域の登録はまだありません。
          </p>
          <p :if={length(@entries) < @total} id="region-entries-capped" class="help">
            はじめの{length(@entries)}件を出しています。エリアで絞り込むと、残りも見られます。
          </p>
          <ul :if={@entries != []} id="region-entries-list" class="card-grid">
            <li :for={entry <- @entries}>
              <.entry_card id={"entry-#{entry.slug}"} entry={entry} />
            </li>
          </ul>
        </section>

        <div class="contrib-prompt">
          <p><strong>{@region.name}の言葉、知っていますか？</strong></p>
          <.link
            navigate={~p"/contribute?region=#{MapData.prefecture_path(@region.path)}"}
            class="btn btn--ghost"
          >
            <.icon name="hero-pencil-square" class="size-5" />投稿する
          </.link>
        </div>
      </div>
    </Layouts.app>
    """
  end

  # ---------------------------------------------------------------------------
  # Private helpers
  # ---------------------------------------------------------------------------

  # Build breadcrumb list from a materialized path.
  # e.g. "jp.aomori.tsugaru" → [{Japan, "jp"}, {Aomori, "jp.aomori"}]
  # The current region itself is excluded (it's the page heading).
  defp build_breadcrumbs(path) do
    labels = String.split(path, ".")

    labels
    |> Enum.drop(-1)
    |> Enum.with_index(1)
    |> Enum.map(fn {_label, depth} ->
      ancestor_path = labels |> Enum.take(depth) |> Enum.join(".")
      region = Regions.get_region_by_path(ancestor_path)
      name = if region, do: region.name, else: ancestor_path
      {name, ancestor_path}
    end)
  end
end
