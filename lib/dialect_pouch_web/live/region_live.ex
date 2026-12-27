defmodule DialectPouchWeb.RegionLive do
  use DialectPouchWeb, :live_view

  alias DialectPouch.{Contributions, Dictionary, Regions}
  alias DialectPouchWeb.{ClientIP, ContributeForm, MapData}

  @page 50
  @rows ~w(あ か さ た な は ま や ら わ その他)

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :rate_key, ClientIP.from_socket(socket))}
  end

  @impl true
  def handle_params(%{"region_path" => path} = params, _uri, socket) do
    socket = load_region(socket, path)
    questions = turn_to(socket.assigns.questions, params["ask"])
    question = if params["ask"] != "free", do: List.first(questions)
    row = if Map.has_key?(socket.assigns.row_counts, params["row"]), do: params["row"]
    limit = page_limit(params, @page)

    {:noreply,
     socket |> assign(questions: questions, question: question) |> load_entries(row, limit)}
  end

  # The question being asked, or asked last, comes first.
  defp turn_to(questions, asked) do
    {before, rest} = Enum.split_while(questions, &(&1 != asked))
    rest ++ before
  end

  defp load_region(%{assigns: %{region: %{path: path}}} = socket, path), do: socket

  defp load_region(socket, path) do
    region =
      Regions.get_region_by_path(path) ||
        raise(Ecto.NoResultsError, queryable: DialectPouch.Regions.Region)

    socket
    |> assign(
      region: region,
      questions: questions(region),
      breadcrumbs: build_breadcrumbs(path),
      page_title: "#{region.name}の方言",
      page: @page
    )
    |> load_counts()
  end

  defp load_counts(%{assigns: %{region: region}} = socket) do
    counts = Dictionary.counts_by_region()
    total = Map.get(counts, region.path, 0)

    rows =
      if total > @page,
        do: Dictionary.count_by_row(region.path),
        else: %{}

    children =
      for child <- region |> Regions.children() |> MapData.north_to_south(),
          count = counts[child.path],
          count < total,
          do: {child, count}

    assign(socket,
      total: total,
      limit: nil,
      row_counts: rows,
      rows: Enum.filter(@rows, &Map.has_key?(rows, &1)),
      children_with_counts: children,
      page_description: "#{region.name}の方言を、意味と出典つきで紹介しています（#{total}件）。"
    )
  end

  defp load_entries(%{assigns: %{row: row, limit: limit}} = socket, row, limit), do: socket

  defp load_entries(%{assigns: assigns} = socket, row, limit) do
    entries = Dictionary.list_published_in_subtree(assigns.region.path, limit, row)

    socket
    |> assign(row: row, limit: limit, count: Map.get(assigns.row_counts, row, assigns.total))
    |> stream_entries(entries)
  end

  @impl true
  def handle_event("next_question", _params, socket) do
    {:noreply, ask(socket, Enum.at(socket.assigns.questions, 1))}
  end

  def handle_event("set_asking", %{"to" => to}, socket) do
    question = if to == "question", do: List.first(socket.assigns.questions)
    {:noreply, ask(socket, question)}
  end

  # The question stays above the thanks, so that it is clear what was answered.
  @impl true
  def handle_info({:contributed, entry}, socket) do
    %{questions: questions, question: question, row: row, limit: limit} = socket.assigns
    open = Enum.reject(questions, &(&1 != question and Contributions.answers?(entry, &1)))
    {:noreply, socket |> assign(:questions, open) |> load_counts() |> load_entries(row, limit)}
  end

  def handle_info(:answered, socket) do
    open = List.delete(socket.assigns.questions, socket.assigns.question)
    {:noreply, socket |> assign(:questions, open) |> ask(List.first(open))}
  end

  defp ask(%{assigns: a} = socket, question) do
    push_patch(socket, to: region_url(a.region.path, question, a.row, a.limit), replace: true)
  end

  defp region_url(path, question, row, limit) do
    query = [ask: question || "free", row: row, n: if(limit > @page, do: limit)]
    params = Enum.reject(query, fn {_, value} -> is_nil(value) end)
    ~p"/r/#{path}" <> "?" <> URI.encode_query(params)
  end

  # Nobody speaks for the whole country.
  defp questions(%{level: :country}), do: []
  defp questions(region), do: Contributions.questions(region.path)

  # What the form does not have to ask.
  defp given(%{level: :country}, _question), do: %{}
  defp given(region, nil), do: %{"region_path" => region.path}
  defp given(region, question), do: %{"region_path" => region.path, "meaning" => question}

  defp teach_title(%{level: :country}, _question), do: "知っていることばを教えてください"
  defp teach_title(region, nil), do: "#{region.name}のことばを教えてください"
  defp teach_title(region, question), do: "「#{question}」を、#{region.name}では何と言いますか？"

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
                class="link-arrow"
              >
                <.icon name="hero-arrow-path" class="size-4" />別の質問にする
              </button>
              <button
                id="region-switch-form"
                type="button"
                phx-click="set_asking"
                phx-value-to={if(@question, do: "free", else: "question")}
                class="link-arrow"
              >
                <.icon name="hero-pencil-square" class="size-4" />
                {if(@question, do: "ほかのことばを教える", else: "質問に答える")}
              </button>
            </div>
          </.teach>
        </section>

        <section id="region-entries" aria-label="この地域の方言">
          <nav :if={@rows != []} id="region-rows" class="picks" aria-label="五十音の行">
            <.link
              :for={row <- [nil | @rows]}
              id={"region-row-#{row || "all"}"}
              patch={region_url(@region.path, @question, row, @page)}
              replace
              class="pick"
              aria-current={@row == row && "true"}
            >
              {row || "すべて"}
            </.link>
          </nav>
          <p :if={@row} id="region-row-count" class="result-status" role="status">
            {@row}{if @row != "その他", do: "行"} {@count}件
          </p>
          <p :if={@shown == 0} id="region-entries-empty" class="empty">
            この地域の登録はまだありません。
          </p>
          <.list_note :if={@has_sources?} />
          <ul :if={@shown > 0} id="region-entries-list" class="card-grid" phx-update="stream">
            <li :for={{id, entry} <- @streams.entries} id={id}>
              <.entry_card id={"entry-#{entry.slug}"} entry={entry} current_region={@region} />
            </li>
          </ul>
          <.more
            id="region-more"
            limit={@limit}
            step={@page}
            remaining={@count - @shown}
            path={&region_url(@region.path, @question, @row, &1)}
          />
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
