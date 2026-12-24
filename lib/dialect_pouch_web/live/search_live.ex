defmodule DialectPouchWeb.SearchLive do
  use DialectPouchWeb, :live_view

  alias DialectPouch.Dictionary.Search
  alias DialectPouch.Regions

  @limit 50

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_tab={:search}>
      <div id="search-page" class="wrap wrap-narrow page">
        <h1 class="page-title">方言を検索</h1>
        <p class="help">ことば・読み・意味・用例・地域の、どれからでも探せます。「沖縄 ありがとう」のように空白で区切ると、絞り込めます。</p>

        <form
          id="search-form"
          phx-change="search"
          phx-submit="search"
          class="searchbar"
          role="search"
        >
          <.search_field
            id="search-input"
            value={@q}
            phx-debounce="300"
            phx-mounted={JS.dispatch("pouch:focus")}
          />
          <button type="submit" class="btn btn--primary">検索</button>
        </form>

        <p id="search-status" class="result-status" role="status">{status(@q, @results)}</p>

        <p :if={@regions != []} id="search-regions" class="row">
          <.link :for={r <- @regions} navigate={~p"/r/#{r.path}"} class="link-arrow">
            <.icon name="hero-map-pin" class="size-4" />{Regions.full_name(r)}の方言の頁へ
          </.link>
        </p>

        <div id="search-results" data-query={@q}>
          <%= cond do %>
            <% @q == "" -> %>
              <div id="search-empty-prompt">
                <.sample_searches />
              </div>
            <% @results == [] -> %>
              <div id="search-no-results" class="empty">
                <p>別の言い方や、もっと短いことばでお試しください。</p>
                <.sample_searches />
              </div>
            <% true -> %>
              <ul id="search-result-list" class="card-grid">
                <li :for={entry <- @results}>
                  <.entry_card id={"entry-#{entry.slug}"} entry={entry} />
                </li>
              </ul>
          <% end %>
        </div>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, page_title: "方言を検索")}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    q = query(params)

    {:noreply,
     assign(socket,
       q: q,
       results: Search.search(q, limit: @limit),
       regions: q |> String.split() |> Enum.flat_map(&Regions.named/1)
     )}
  end

  # Replaces the history entry: typing 「なまら」 letter by letter should take
  # one press of the back button to leave, not three.
  @impl true
  def handle_event("search", params, socket) do
    {:noreply, push_patch(socket, to: ~p"/search?q=#{query(params)}", replace: true)}
  end

  defp query(%{"q" => q}) when is_binary(q), do: q |> String.trim() |> String.slice(0, 100)
  defp query(_params), do: ""

  defp status("", _results), do: "ことばを入れると、ここに結果が出ます。"
  defp status(q, []), do: "「#{q}」は見つかりませんでした。"

  defp status(_q, results) when length(results) == @limit,
    do: "はじめの#{@limit}件を出しています。ことばを足すと絞れます。"

  defp status(_q, results), do: "#{length(results)}件見つかりました"
end
