defmodule DialectPouchWeb.RegionLive do
  use DialectPouchWeb, :live_view

  alias DialectPouch.{Contributions, Dictionary, Regions}
  alias DialectPouchWeb.{ClientIP, ContributeForm, MapData}

  @page 200

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :rate_key, ClientIP.from_socket(socket))}
  end

  @impl true
  def handle_params(%{"region_path" => path}, _uri, socket) do
    region = Regions.get_region_by_path(path)

    if is_nil(region) do
      raise Ecto.NoResultsError, queryable: DialectPouch.Regions.Region
    end

    {:noreply,
     socket
     |> assign(:region, region)
     |> assign(:limit, @page)
     |> assign(:asking?, true)
     |> assign(:questions, questions(region))
     |> assign(:breadcrumbs, build_breadcrumbs(path))
     |> assign(:page_title, "#{region.name}の方言")
     |> load()}
  end

  @impl true
  def handle_event("more", _params, socket) do
    {:noreply, socket |> update(:limit, &(&1 + @page)) |> load()}
  end

  def handle_event("next_question", _params, socket) do
    {:noreply, update(socket, :questions, fn [asked | rest] -> rest ++ [asked] end)}
  end

  def handle_event("set_asking", %{"to" => to}, socket) do
    {:noreply, assign(socket, :asking?, to == "question")}
  end

  # Someone taught a word here: show it, and go on to the next question.
  @impl true
  def handle_info({:contributed, entry}, socket) do
    open = Enum.reject(socket.assigns.questions, &Contributions.answers?(entry, &1))
    {:noreply, socket |> assign(:questions, open) |> load()}
  end

  defp load(%{assigns: %{region: region, limit: limit}} = socket) do
    path = region.path
    counts = Dictionary.counts_by_region()
    # The list is capped, so its length is not the total for 日本 as a whole.
    total = Map.get(counts, path, 0)

    # A child that holds everything here narrows nothing (青森県 → 津軽).
    children_with_counts =
      for child <- region |> Regions.children() |> MapData.north_to_south(),
          count = counts[child.path],
          count < total,
          do: {child, count}

    socket
    |> assign(:entries, Dictionary.list_published_in_subtree(path, limit))
    |> assign(:total, total)
    |> assign(:children_with_counts, children_with_counts)
    |> assign(:page_description, "#{region.name}の方言を、意味と出典つきで紹介しています（#{total}件）。")
  end

  # Nobody speaks for the whole country.
  defp questions(%{level: :country}), do: []
  defp questions(region), do: Contributions.questions(region.path)

  defp question(%{asking?: true, questions: [word | _]}), do: word
  defp question(_assigns), do: nil

  # What the form does not have to ask.
  defp given(%{level: :country}, _question), do: %{}
  defp given(region, nil), do: %{"region_path" => region.path}
  defp given(region, question), do: %{"region_path" => region.path, "meaning" => question}

  defp teach_title(%{level: :country}, _question), do: "知っていることばを教えてください"
  defp teach_title(region, nil), do: "#{region.name}のことばを教えてください"
  defp teach_title(region, question), do: "「#{question}」を、#{region.name}では何と言いますか？"

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :question, question(assigns))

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

        <section id="region-teach" aria-label="ことばを教える">
          <.teach
            id="region-teach-box"
            title={teach_title(@region, @question)}
            action={if(@question, do: "答える", else: "教える")}
          >
            <.live_component
              module={ContributeForm}
              id="region-add"
              rate_key={@rate_key}
              given={given(@region, @question)}
            />
            <div :if={@questions != []} class="teach__other">
              <button
                :if={@question && length(@questions) > 1}
                id="region-next-question"
                type="button"
                phx-click="next_question"
                class="btn btn--quiet"
              >
                別の質問にする
              </button>
              <button
                id="region-switch-form"
                type="button"
                phx-click="set_asking"
                phx-value-to={if(@question, do: "free", else: "question")}
                class="btn btn--quiet"
              >
                {if(@question, do: "ほかのことばを教える", else: "質問に答える")}
              </button>
            </div>
          </.teach>
        </section>

        <section id="region-entries" aria-label="この地域の方言">
          <p :if={@entries == []} id="region-entries-empty" class="empty">
            この地域の登録はまだありません。
          </p>
          <ul :if={@entries != []} id="region-entries-list" class="card-grid">
            <li :for={entry <- @entries}>
              <.entry_card id={"entry-#{entry.slug}"} entry={entry} />
            </li>
          </ul>
          <button
            :if={length(@entries) < @total}
            id="region-more"
            type="button"
            phx-click="more"
            class="btn btn--ghost more"
          >
            もっと見る（残り{@total - length(@entries)}件）
          </button>
        </section>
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
