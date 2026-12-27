defmodule DialectPouchWeb.SearchLive do
  use DialectPouchWeb, :live_view

  alias DialectPouch.Dictionary.{Search, Spelling}
  alias DialectPouch.Regions
  alias DialectPouchWeb.{ClientIP, ContributeForm}

  @page 50

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_tab={:search}>
      <div id="search-page" class="wrap wrap-narrow page">
        <h1 class="page-title">方言を検索</h1>
        <p class="help">ことば・読み・意味・用例・地域の、どれからでも探せます。「沖縄 ありがとう」のように空白で区切ると、絞り込めます。</p>

        <.form
          for={@form}
          id="search-form"
          phx-change="search"
          phx-submit="search"
          class="searchbar"
          role="search"
        >
          <.search_field
            id="search-input"
            value={@form[:q].value}
            phx-debounce="300"
            phx-mounted={JS.dispatch("pouch:focus")}
          />
          <button type="submit" class="btn btn--primary">検索</button>
        </.form>

        <p id="search-status" class="result-status" role="status">{status(@q, @shown, @more?)}</p>

        <p :if={@regions != []} id="search-regions" class="row">
          <.link :for={r <- @regions} navigate={~p"/r/#{r.path}"} class="link-arrow">
            <.icon name="hero-map-pin" class="size-4" />{Regions.full_name(r)}の方言の頁へ
          </.link>
        </p>

        <%!-- 一覧が長いので、下の枠へ飛べるようにする --%>
        <p :if={@teach && @shown > 0} class="row search-jump">
          <a href="#search-teach" class="link-arrow">
            <.icon name="hero-pencil-square" class="size-4" />ほかの言い方を教える
          </a>
        </p>

        <div id="search-results" data-query={@q}>
          <%= cond do %>
            <% @q == "" -> %>
              <div id="search-empty-prompt">
                <.sample_searches />
              </div>
            <% @shown == 0 -> %>
              <div id="search-no-results" class="empty">
                <p>別の言い方や、もっと短いことばでお試しください。</p>
                <.sample_searches />
              </div>
            <% true -> %>
              <.list_note :if={@has_sources?} />
              <ul id="search-result-list" class="card-grid" phx-update="stream">
                <li :for={{id, entry} <- @streams.entries} id={id}>
                  <.entry_card id={"entry-#{entry.slug}"} entry={entry} />
                </li>
              </ul>
              <.more
                :if={@more?}
                id="search-more"
                limit={@limit}
                step={@page}
                path={fn n -> ~p"/search?q=#{@q}&n=#{n}" end}
              />
          <% end %>
        </div>

        <section :if={@teach} id="search-teach" aria-label="ことばを教える">
          <.teach id={"#{@teach.id}-box"} title={teach_title(@teach)} action="教える">
            <.live_component
              module={ContributeForm}
              id={@teach.id}
              rate_key={@rate_key}
              given={@teach.given}
              prefill={@teach.prefill}
            />
          </.teach>
        </section>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, page_title: "方言を検索", rate_key: ClientIP.from_socket(socket))}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    q = query(params)
    limit = page_limit(params, @page)
    regions = q |> String.split() |> Enum.flat_map(&Regions.named/1)
    {results, more?} = results(q, limit)

    {:noreply,
     socket
     |> assign(
       q: q,
       form: to_form(%{"q" => q}),
       limit: limit,
       page: @page,
       more?: more?,
       regions: regions,
       # More results of the same search leave what is being typed alone.
       teach:
         if(q == socket.assigns[:q], do: socket.assigns.teach, else: teach(q, results, regions))
     )
     |> stream_entries(results)}
  end

  defp results(q, limit) do
    {shown, rest} = Search.search(q, limit: limit + 1) |> Enum.split(limit)
    {shown, rest != []}
  end

  # The form stays, with its thanks.
  @impl true
  def handle_info({:contributed, _entry}, socket) do
    {results, more?} = results(socket.assigns.q, socket.assigns.limit)
    {:noreply, socket |> assign(:more?, more?) |> stream_entries(results)}
  end

  # Replaces the history entry: typing 「なまら」 letter by letter should take
  # one press of the back button to leave, not three.
  @impl true
  def handle_event("search", params, socket) do
    q = query(params)

    if q == socket.assigns.q do
      {:noreply, socket}
    else
      {:noreply, push_patch(socket, to: ~p"/search?q=#{q}", replace: true)}
    end
  end

  # What to ask of someone who searched for `q`: nothing if the word itself is here;
  # their own word for it if `q` is a standard word; otherwise what `q` means.
  defp teach("", _results, _regions), do: nil

  defp teach(q, results, regions) do
    forms = Spelling.variants(q)
    one_word? = not (q =~ ~r/\s/u) and regions == [] and String.length(q) <= 50

    cond do
      Enum.any?(results, &(&1.headword in forms or &1.reading in forms)) -> nil
      not one_word? -> if results == [], do: teach_form(:any, q, %{}, %{})
      in_meanings?(results, forms) -> teach_form(:meaning, q, %{"meaning" => q}, %{})
      true -> teach_form(:word, q, %{}, %{"headword" => q})
    end
  end

  # Meanings are written in standard Japanese, so what turns up in them is a standard word.
  defp in_meanings?(results, forms),
    do: Enum.any?(results, fn e -> Enum.any?(e.senses, &String.contains?(&1.gloss, forms)) end)

  # A new search is a new form: the id changes with it.
  defp teach_form(kind, q, given, prefill) do
    %{id: "teach-#{:erlang.phash2({kind, q})}", kind: kind, q: q, given: given, prefill: prefill}
  end

  defp teach_title(%{kind: :any}), do: "知っていることばを教える"
  defp teach_title(%{kind: :meaning, q: q}), do: "「#{q}」を、あなたの地域では何と言いますか？"
  defp teach_title(%{kind: :word, q: q}), do: "「#{q}」を、知っていたら教えてください"

  defp query(%{"q" => q}) when is_binary(q),
    do: q |> String.replace(<<0>>, "") |> String.trim() |> String.slice(0, 100)

  defp query(_params), do: ""

  defp status("", _, _), do: "ことばを入れると、ここに結果が出ます。"
  defp status(q, 0, _), do: "「#{q}」は見つかりませんでした。"
  defp status(_, shown, true), do: "はじめの#{shown}件を出しています。ことばを足すと絞れます。"
  defp status(_, shown, false), do: "#{shown}件見つかりました"
end
