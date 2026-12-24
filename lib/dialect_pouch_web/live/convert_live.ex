defmodule DialectPouchWeb.ConvertLive do
  use DialectPouchWeb, :live_view

  import DialectPouchWeb.ProvenanceComponents, only: [source_name: 1]

  alias DialectPouch.Conversion
  alias DialectPouch.Regions
  alias DialectPouchWeb.MapData

  @word_samples ~w(とても かわいい ありがとう だめ)
  @sentence_samples ~w(とてもかわいい 本当にありがとう 疲れたから帰ろう)
  @max_sentence 200

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "標準語を方言に変換")
     |> assign(:mode, :word)
     |> assign(:region_path, nil)
     |> assign(:region_options, region_options())
     |> assign(:word_samples, @word_samples)
     |> assign(:sentence_samples, @sentence_samples)
     |> assign(:word, "")
     |> assign(:candidates, [])
     |> assign(:sentence, "")
     |> assign(:max_sentence, @max_sentence)
     |> assign(:converted, [])}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_tab={:convert}>
      <div id="convert-page" class="wrap wrap-narrow page">
        <h1 class="page-title">標準語を方言に変換</h1>
        <p class="help">登録済みの方言だけを出します。見つからないときは、推測せずに「データなし」と出します。</p>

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
          <form
            id="convert-word-form"
            phx-change="convert_word"
            phx-submit="convert_word"
            class="form-2col form-2col--keep"
          >
            <div class="fieldset">
              <label class="label" for="convert-word-input">標準語</label>
              <input
                id="convert-word-input"
                type="text"
                name="word"
                value={@word}
                phx-debounce="300"
                placeholder="例: とても"
                autocomplete="off"
                class="field"
              />
            </div>
            <.region_select id="convert-word-region" value={@region_path} options={@region_options} />
          </form>

          <p class="result-status" role="status">{word_status(@word, @candidates)}</p>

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
              <% @candidates == [] -> %>
                <div id="convert-word-none" class="empty">
                  <p>登録済みの方言だけを出すため、推測した方言は出しません。</p>
                  <p :if={@region_path}>地域を「全国」にすると、見つかることがあります。</p>
                </div>
              <% true -> %>
                <ul id="convert-word-list" class="card-grid">
                  <li :for={c <- @candidates}>
                    <.entry_card
                      id={"convert-candidate-#{c.slug}"}
                      entry={c}
                      source={c.provenance && source_name(c.provenance)}
                    />
                  </li>
                </ul>
            <% end %>
          </div>
        </section>

        <%!-- 文章 --%>
        <section :if={@mode == :sentence} id="convert-sentence" aria-label="文章の変換">
          <form
            id="convert-sentence-form"
            phx-change="convert_sentence"
            phx-submit="convert_sentence"
            class="form-stack"
          >
            <div class="fieldset">
              <label class="label" for="convert-sentence-input">標準語の文章</label>
              <textarea
                id="convert-sentence-input"
                name="sentence"
                rows="3"
                maxlength={@max_sentence}
                phx-debounce="400"
                placeholder="例: とてもかわいい"
                class="field"
              >{Phoenix.HTML.Form.normalize_value("textarea", @sentence)}</textarea>
            </div>
            <.region_select
              id="convert-sentence-region"
              value={@region_path}
              options={@region_options}
            />
          </form>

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
                <p class="convert-out" phx-no-format><.segment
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

  attr :id, :string, required: true
  attr :value, :string, required: true
  attr :options, :list, required: true

  defp region_select(assigns) do
    ~H"""
    <div class="fieldset">
      <label class="label" for={@id}>地域</label>
      <select id={@id} name="region_path" class="field">
        <option :for={{label, path} <- @options} value={path} selected={@value == nilify(path)}>
          {label}
        </option>
      </select>
    </div>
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
  def handle_event("set_mode", %{"mode" => mode}, socket) do
    {:noreply, socket |> assign(:mode, parse_mode(mode)) |> convert()}
  end

  def handle_event("convert_word", params, socket) do
    word = params |> Map.get("word", "") |> String.trim()

    {:noreply,
     socket |> assign(word: word, region_path: region_path(params, socket)) |> convert()}
  end

  def handle_event("convert_sentence", params, socket) do
    sentence = params |> Map.get("sentence", "") |> String.slice(0, @max_sentence)

    {:noreply,
     socket |> assign(sentence: sentence, region_path: region_path(params, socket)) |> convert()}
  end

  # ---------------------------------------------------------------------------
  # Helpers
  # ---------------------------------------------------------------------------

  # The two modes share the region, so whichever is shown is worked out anew.
  defp convert(%{assigns: %{mode: :word} = assigns} = socket) do
    assign(socket, :candidates, Conversion.convert_word(assigns.word, assigns.region_path))
  end

  # One line per region that has a word for something in the sentence.
  defp convert(%{assigns: %{sentence: sentence, region_path: path}} = socket) do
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
  defp region_path(%{"region_path" => path}, _socket), do: nilify(path)
  defp region_path(_params, socket), do: socket.assigns.region_path

  # Region <select> options: "全国" (no filter) + each prefecture, north to south.
  defp region_options do
    prefectures =
      Regions.roots() |> Enum.flat_map(&Regions.children/1) |> MapData.north_to_south()

    [{"全国", ""}] ++ Enum.map(prefectures, &{&1.name, &1.path})
  end

  defp nilify(""), do: nil
  defp nilify(nil), do: nil
  defp nilify(value) when is_binary(value), do: value

  defp word_status("", _candidates), do: "標準語を入れるか、例を押してください。"
  defp word_status(word, []), do: "「#{word}」はデータなしです。"
  defp word_status(word, candidates), do: "「#{word}」にあたる方言 #{length(candidates)}件"

  defp sentence_status("", _converted), do: "文章を入れるか、例を押してください。"
  defp sentence_status(_sentence, []), do: "この文には、方言に置きかえられることばがありませんでした。"
  defp sentence_status(_sentence, _converted), do: "色の付いた所が方言です。上の小さな字が、もとの標準語です。"

  defp dialects_hint(%{dialects: [_, _ | _] = dialects}),
    do: "ほかの言い方: " <> Enum.join(dialects, "、")

  defp dialects_hint(_), do: nil
end
