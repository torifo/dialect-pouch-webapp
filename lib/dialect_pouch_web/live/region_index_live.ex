defmodule DialectPouchWeb.RegionIndexLive do
  use DialectPouchWeb, :live_view

  alias DialectPouch.Regions
  alias DialectPouch.Dictionary
  alias DialectPouchWeb.MapData

  @impl true
  def mount(_params, _session, socket) do
    counts = Dictionary.counts_by_region()

    listed =
      Regions.roots()
      |> Enum.flat_map(&Regions.children/1)
      |> Enum.filter(&counts[&1.path])
      |> MapData.north_to_south()
      |> Enum.group_by(&MapData.region_of(&1.path), &{&1, counts[&1.path]})

    areas = MapData.regions()

    groups =
      for %{region: name, color: color} <- areas ++ [%{region: "そのほか", color: "#6B5F50"}],
          regions = listed[name],
          do: %{name: name, color: color, regions: regions}

    {:ok,
     socket
     |> assign(:groups, groups)
     |> assign(:tiles, MapData.tiles(counts))
     |> assign(:areas, areas)
     |> assign(:page_title, "地域から探す")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_tab={:regions}>
      <div id="region-index-page" class="wrap wrap-narrow page">
        <h1 class="page-title">地域から探す</h1>

        <.japan_map tiles={@tiles} regions={@areas} />

        <p :if={@groups == []} id="region-index-empty" class="empty">
          現在、登録されている地域データはありません。
        </p>

        <div :if={@groups != []} id="region-index-list">
          <section :for={group <- @groups} class="area">
            <h2 class="area__name"><i style={"background:#{group.color}"}></i>{group.name}</h2>
            <div class="regrid">
              <.link
                :for={{region, count} <- group.regions}
                navigate={~p"/r/#{region.path}"}
                id={"region-item-#{region.path}"}
                data-region-path={region.path}
                data-region-level={region.level}
                class="regrid__item"
              >
                <span class="regrid__name">{region.name}</span>
                <span class="regrid__count">{count}件</span>
              </.link>
            </div>
          </section>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
