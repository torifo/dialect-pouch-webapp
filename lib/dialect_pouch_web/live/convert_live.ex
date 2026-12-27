defmodule DialectPouchWeb.ConvertLive do
  use DialectPouchWeb, :live_view

  import DialectPouchWeb.ProvenanceComponents, only: [source_name: 1]

  alias DialectPouch.Conversion
  alias DialectPouch.Regions
  alias DialectPouchWeb.MapData

  @word_samples ~w(とても かわいい ありがとう だめ)
  @sentence_samples ~w(とてもかわいい 本当にありがとう 疲れたから帰ろう)
  @max_sentence 200
  @page 30

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "標準語を方言に変換")
     |> assign(:page, @page)
     |> assign(:region_options, region_options())
     |> assign(:word_samples, @word_samples)
     |> assign(:sentence_samples, @sentence_samples)
     |> assign(:word, "")
     |> assign(:sentence, "")
     |> assign(:max_sentence, @max_sentence)
     |> assign(:converted, [])}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    mode = parse_mode(params["mode"])
    region = region_path(params["region"], socket.assigns.region_options)
    socket = assign(socket, mode: mode, region_path: region)

    case mode do
      :word ->
        word = params["word"] |> text() |> String.trim()
        limit = page_limit(params, @page)
        candidates = Conversion.convert_word(word, region)

        {:noreply,
         socket
         |> assign(
           word: word,
           limit: limit,
           total: length(candidates),
           form: to_form(%{"word" => word, "region_path" => region || ""})
         )
         |> stream_entries(Enum.take(candidates, limit))}

      :sentence ->
        sentence = params["text"] |> text() |> String.slice(0, @max_sentence)
        form = to_form(%{"sentence" => sentence, "region_path" => region || ""})
        {:noreply, socket |> assign(sentence: sentence, form: form) |> convert_sentence()}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_tab={:convert}>
      <div id="convert-page" class="wrap wrap-narrow page">
        <h1 class="page-title">標準語を方言に変換</h1>
        <p class="help">登録済みの方言だけを出します。</p>

        <div id="convert-tabs" class="tabs" role="group" aria-label="変換するもの">
          <button
            :for={{mode, label} <- [word: "ことば", sentence: "文章"]}
            id={"convert-tab-#{mode}"}
            type="button"
            phx-click="set_mode"
            phx-value-mode={mode}
            aria-pressed={to_string(@mode == mode)}
            class="tab"
          >
            {label}
          </button>
        </div>

        <%!-- ことば --%>
        <section :if={@mode == :word} id="convert-word" aria-label="ことばの変換">
          <.form
            for={@form}
            id="convert-word-form"
            phx-change="convert_word"
            phx-submit="convert_word"
            class="form-2col form-2col--keep"
          >
            <.input
              field={@form[:word]}
              id="convert-word-input"
              label="標準語"
              phx-debounce="300"
              placeholder="例: とても"
              autocomplete="off"
            />
            <.input
              field={@form[:region_path]}
              id="convert-word-region"
              type="select"
              label="地域"
              options={@region_options}
            />
          </.form>

          <p class="result-status" role="status">{word_status(@word, @total)}</p>

          <div id="convert-word-results" data-word={@word}>
            <%= cond do %>
              <% @word == "" -> %>
                <div id="convert-word-prompt" class="picks">
                  <button
                    :for={sample <- @word_samples}
                    type="button"
                    phx-click="convert_word"
                    phx-value-word={sample}
                    class="pick"
                  >
                    {sample}
                  </button>
                </div>
              <% @total == 0 -> %>
                <div id="convert-word-none" class="empty">
                  <p :if={@region_path}>地域を「全国」にすると、見つかることがあります。</p>
                  <div class="row">
                    <.link
                      id="convert-search"
                      navigate={~p"/search?q=#{@word}"}
                      class="btn btn--ghost"
                    >
                      検索で探す
                    </.link>
                    <.link
                      id="convert-teach"
                      navigate={~p"/contribute?meaning=#{@word}"}
                      class="btn btn--ghost"
                    >
                      この意味の方言を教える
                    </.link>
                  </div>
                </div>
              <% true -> %>
                <.list_note :if={@has_sources?} />
                <ul id="convert-word-list" class="card-grid" phx-update="stream">
                  <li :for={{id, c} <- @streams.entries} id={id}>
                    <.entry_card
                      id={"convert-candidate-#{c.slug}"}
                      entry={c}
                      source={c.provenance && source_name(c.provenance)}
                    />
                  </li>
                </ul>
                <.more
                  id="convert-more"
                  limit={@limit}
                  step={@page}
                  remaining={@total - @shown}
                  path={&convert_url(:word, @word, @region_path, &1)}
                />
            <% end %>
          </div>
        </section>

        <%!-- 文章 --%>
        <section :if={@mode == :sentence} id="convert-sentence" aria-label="文章の変換">
          <.form
            for={@form}
            id="convert-sentence-form"
            phx-change="convert_sentence"
            phx-submit="convert_sentence"
            class="form-stack"
          >
            <.input
              field={@form[:sentence]}
              id="convert-sentence-input"
              type="textarea"
              label="標準語の文章"
              rows="3"
              maxlength={@max_sentence}
              phx-debounce="400"
              placeholder="例: とてもかわいい"
            />
            <.input
              field={@form[:region_path]}
              id="convert-sentence-region"
              type="select"
              label="地域"
              options={@region_options}
            />
          </.form>

          <p class="result-status" role="status">{sentence_status(@sentence, @converted)}</p>

          <div id="convert-sentence-result">
            <div :if={@sentence == ""} id="convert-sentence-prompt" class="picks">
              <button
                :for={sample <- @sentence_samples}
                type="button"
                phx-click="convert_sentence"
                phx-value-sentence={sample}
                class="pick"
              >
                {sample}
              </button>
            </div>
            <ul id="convert-sentence-output" class="convert-list">
              <li :for={{region, segments} <- @converted} id={"convert-in-#{region.path}"}>
                <.link navigate={~p"/r/#{region.path}"} class="link-arrow">
                  <.icon name="hero-map-pin" class="size-4" />{Regions.full_name(region)}
                </.link>
                <p
                  class={["convert-out", short_clauses?(@sentence) && "convert-out--clauses"]}
                  phx-no-format
                ><.segment
                    :for={{segment, idx} <- Enum.with_index(segments)} segment={segment} id={"#{region.path}-#{idx}"} /></p>
              </li>
            </ul>
            <p :if={@converted != []} class="help">
              方言ポーチにあることばを、そのまま置きかえています。文としては不自然になることもあります。
            </p>
          </div>
        </section>
      </div>
    </Layouts.app>
    """
  end

  # 置き換わった語は、もとの標準語を上に小さく添える。id に語を入れるのは、
  # 語が変わるたびに作り直して、変わった動きを見せるため。
  attr :segment, :any, required: true
  attr :id, :string, required: true

  defp segment(%{segment: {:plain, text}} = assigns) do
    assigns = assign(assigns, :text, text)
    ~H|<span id={"convert-seg-#{@id}"}>{@text}</span>|
  end

  defp segment(%{segment: {:match, match}} = assigns) do
    assigns = assign(assigns, :match, match)

    # .convert-out は空白をそのまま見せるので、タグの間に改行を入れない
    ~H|<ruby
  id={"convert-seg-#{@id}-#{@match.standard}"}
  class="conv-token"
  title={dialects_hint(@match)}
  phx-no-format
><span>{@match.chosen}</span><rt><span>{@match.standard}</span></rt></ruby>|
  end

  @impl true
  def handle_event("set_mode", %{"mode" => value}, socket) do
    mode = parse_mode(value)
    input = if mode == :sentence, do: socket.assigns.sentence, else: socket.assigns.word
    patch_conversion(socket, mode, input, socket.assigns.region_path)
  end

  def handle_event("convert_word", params, socket) do
    patch_conversion(
      socket,
      :word,
      String.trim(text(params["word"])),
      selected_region(params, socket)
    )
  end

  def handle_event("convert_sentence", params, socket) do
    sentence = String.slice(text(params["sentence"]), 0, @max_sentence)
    patch_conversion(socket, :sentence, sentence, selected_region(params, socket))
  end

  defp patch_conversion(socket, mode, input, region) do
    # 再接続で同じ入力が届いても、開いた件数を戻さない。
    a = socket.assigns
    current = if a.mode == :sentence, do: a.sentence, else: a.word

    if {mode, input, region} == {a.mode, current, a.region_path} do
      {:noreply, socket}
    else
      {:noreply, push_patch(socket, to: convert_url(mode, input, region), replace: true)}
    end
  end

  defp convert_url(mode, input, region, limit \\ nil) do
    fields = if mode == :sentence, do: [mode: "sentence", text: input], else: [word: input]
    query = Enum.reject(fields ++ [region: region, n: limit], fn {_, v} -> v in [nil, ""] end)
    if query == [], do: ~p"/convert", else: ~p"/convert" <> "?" <> URI.encode_query(query)
  end

  defp text(value) when is_binary(value), do: String.replace(value, <<0>>, "")
  defp text(_), do: ""

  defp convert_sentence(%{assigns: %{sentence: ""}} = socket), do: assign(socket, :converted, [])

  defp convert_sentence(%{assigns: %{sentence: sentence, region_path: path}} = socket) do
    converted =
      sentence
      |> Conversion.convert_sentence_by_region()
      |> Enum.filter(fn {r, _} -> path == nil or MapData.prefecture_path(r.path) == path end)
      |> MapData.north_to_south(&elem(&1, 0))

    assign(socket, :converted, converted)
  end

  defp parse_mode("sentence"), do: :sentence
  defp parse_mode(_), do: :word

  # The sample buttons send no region: keep the one already chosen.
  defp selected_region(params, socket) do
    path = Map.get(params, "region_path", socket.assigns.region_path)
    region_path(path, socket.assigns.region_options)
  end

  defp region_path(path, options) do
    if path != "" and List.keymember?(options, path, 1), do: path
  end

  # Region <select> options: "全国" (no filter) + each prefecture, north to south.
  defp region_options do
    prefectures =
      Regions.roots() |> Enum.flat_map(&Regions.children/1) |> MapData.north_to_south()

    [{"全国", ""}] ++ Enum.map(prefectures, &{&1.name, &1.path})
  end

  defp word_status("", _total), do: "標準語を入れるか、例を押してください。"
  defp word_status(word, 0), do: "「#{word}」にあたる方言は、まだ載っていません。"
  defp word_status(word, total), do: "「#{word}」にあたる方言 #{total}件"

  # A clause has to fit on one line of a phone to be kept whole.
  defp short_clauses?(sentence),
    do: sentence |> String.split(~r/[、。！？\s]+/u) |> Enum.all?(&(String.length(&1) <= 12))

  defp sentence_status("", _converted), do: "文章を入れるか、例を押してください。"
  defp sentence_status(_sentence, []), do: "この文には、方言に置きかえられることばがありませんでした。"
  defp sentence_status(_sentence, _converted), do: "色の付いた所が方言です。上の小さな字が、もとの標準語です。"

  defp dialects_hint(%{dialects: [_chosen | others]}) when others != [],
    do: "ほかの言い方: " <> Enum.join(others, "、")

  defp dialects_hint(_), do: nil
end
