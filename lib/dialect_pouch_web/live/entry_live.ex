defmodule DialectPouchWeb.EntryLive do
  use DialectPouchWeb, :live_view

  import DialectPouchWeb.ProvenanceComponents

  alias DialectPouch.{Dictionary, Feedback, Regions}
  alias DialectPouchWeb.{ClientIP, ContributeForm, MapData}

  # 「とても」 has more than sixty: enough to fill several screens of a phone.
  @same_meaning_shown 12

  @impl true
  def mount(%{"slug" => slug}, _session, socket) do
    entry = Dictionary.get_published_by_slug(slug)

    if is_nil(entry) do
      raise Ecto.NoResultsError, queryable: DialectPouch.Dictionary.Entry
    end

    {:ok,
     socket
     |> assign(:entry, entry)
     |> assign(:page_title, "「#{entry.headword}」の意味")
     |> assign(:page_description, page_description(entry))
     |> assign(:noindex, not Dictionary.for_search?(entry))
     |> assign(:rate_key, ClientIP.from_socket(socket))
     |> assign(:same_meaning, Enum.split(same_meaning(entry), @same_meaning_shown))
     |> assign(:sense, List.first(entry.senses))
     |> assign(:remark_form, to_form(%{}))
     |> assign(:remark_error, nil)
     |> assign(:remark_sent?, false)
     |> assign(:remarks, Feedback.list_remarks(entry.id))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} back={~p"/search"}>
      <article id="entry-page" data-slug={@entry.slug} class="wrap wrap-narrow page">
        <%!-- JSON-LD structured data --%>
        {Phoenix.HTML.raw(json_ld(@entry))}

        <.link href={~p"/search"} data-back id="entry-nav-back" class="link-arrow pc-only">
          <.icon name="hero-arrow-left" class="size-4" />戻る
        </.link>

        <div id="entry-header" class="entry-hero">
          <div class="row">
            <h1 id="entry-headword" class="entry-hero__word">{@entry.headword}</h1>
            <.reliability_badge provenance={@entry.provenance} />
          </div>
          <p :if={@entry.provenance.reliability != :verified} id="entry-reliability" class="help">
            {if @entry.provenance.kind == :user,
              do: "使っている人から教わったことばです。",
              else: "出典はありますが、正しいかは、まだ確かめていません。"}
          </p>
          <p :if={reading = distinct_reading(@entry)} id="entry-reading" class="entry-hero__reading">
            【{reading}】
          </p>
          <div class="row">
            <.link
              :for={er <- @entry.entry_regions}
              id={"entry-header-region-#{er.region.path}"}
              navigate={~p"/r/#{er.region.path}"}
              data-region-level={er.region.level}
              class="link-arrow"
            >
              <.icon name="hero-map-pin" class="size-4" />{Regions.full_name(er.region)}の方言
            </.link>
          </div>
        </div>

        <section id="entry-senses" aria-labelledby="entry-senses-title" class="dsec">
          <h2 id="entry-senses-title" class="dsec__label">意味</h2>
          <ol class="senses">
            <li
              :for={{sense, idx} <- Enum.with_index(@entry.senses, 1)}
              id={"entry-sense-#{idx}"}
              class="sense"
            >
              <span :if={length(@entry.senses) > 1} class="sense__num" aria-hidden="true">{idx}</span>
              <div>
                <p class="sense__gloss">{sense.gloss}</p>
                <p :if={sense.standard_lemma} class="sense__std">
                  標準語：<strong>{sense.standard_lemma}</strong>
                </p>
                <p :if={sense.note} class="sense__std">{sense.note}</p>
              </div>
            </li>
          </ol>
          <p :if={@entry.senses == []} class="help">意味情報がありません。</p>
        </section>

        <section
          :if={@entry.examples != []}
          id="entry-examples"
          aria-labelledby="entry-examples-title"
          class="dsec"
        >
          <h2 id="entry-examples-title" class="dsec__label">用例</h2>
          <ul class="examples">
            <li
              :for={{ex, idx} <- Enum.with_index(@entry.examples, 1)}
              id={"entry-example-#{idx}"}
              class="example"
            >
              <.icon name="hero-chat-bubble-left" class="size-5 shrink-0" />
              <div>
                <p>{ex.text}</p>
                <p :if={ex.translation} class="help">{ex.translation}</p>
              </div>
            </li>
          </ul>
        </section>

        <section
          :if={@same_meaning != {[], []}}
          id="entry-same-meaning"
          aria-labelledby="entry-same-meaning-title"
          class="dsec"
        >
          <h2 id="entry-same-meaning-title" class="dsec__label">
            「{hd(@entry.senses).standard_lemma}」の、ほかの言い方
          </h2>
          <.word_grid words={elem(@same_meaning, 0)} />
          <details
            :if={elem(@same_meaning, 1) != []}
            id="entry-same-meaning-more"
            class="fold"
            phx-mounted={JS.ignore_attributes(["open"])}
          >
            <summary>ほかの言い方をもっと見る（{length(elem(@same_meaning, 1))}件）</summary>
            <.word_grid words={elem(@same_meaning, 1)} />
          </details>
        </section>

        <section :if={@sense} id="entry-teach" aria-labelledby="entry-teach-title" class="dsec">
          <h2 id="entry-teach-title" class="dsec__label">あなたの地域では？</h2>
          <.teach
            id="entry-same-word-box"
            title={"「#{@entry.headword}」を、ほかの地域でも使いますか？"}
            action="地域を選ぶ"
          >
            <.live_component
              module={ContributeForm}
              id="entry-same-word"
              rate_key={@rate_key}
              given={
                %{
                  "headword" => @entry.headword,
                  "reading" => @entry.reading,
                  "meaning" => @sense.gloss
                }
              }
            />
          </.teach>
          <.teach
            id="entry-own-word-box"
            title={"「#{standard_word(@sense)}」を、あなたの地域では何と言いますか？"}
            action="教える"
          >
            <.live_component
              module={ContributeForm}
              id="entry-own-word"
              rate_key={@rate_key}
              given={%{"meaning" => standard_word(@sense)}}
            />
          </.teach>
        </section>

        <section id="entry-provenance" aria-labelledby="entry-provenance-title" class="dsec">
          <h2 id="entry-provenance-title" class="dsec__label">出典</h2>
          <.provenance_badge provenance={@entry.provenance} />
          <button
            :if={@entry.provenance.kind == :user}
            id="report-entry"
            type="button"
            phx-click="report_entry"
            data-confirm="このことばを通報しますか？"
            class="btn btn--quiet"
          >
            このことばを通報
          </button>
        </section>

        <section id="entry-remarks" aria-labelledby="entry-remarks-title" class="dsec">
          <h2 id="entry-remarks-title" class="dsec__label">この言葉への声</h2>

          <ul :if={@remarks != []} id="remark-list" class="card-grid">
            <li :for={r <- @remarks} id={"remark-#{r.id}"} class="card remark">
              <div class="row">
                <span class="badge badge--user">{remark_kind_label(r.kind)}</span>
                <span class="help">— {r.author_nickname}</span>
                <button
                  type="button"
                  phx-click="report_remark"
                  phx-value-id={r.id}
                  data-confirm="この投稿を通報しますか？"
                  class="btn btn--quiet"
                >
                  通報
                </button>
              </div>
              <p>{r.body}</p>
            </li>
          </ul>

          <p :if={@remarks == []} class="help">
            まだ声はありません。「いまも使う」「ここが違う」など、知っていることを教えてください。
          </p>

          <.form
            for={@remark_form}
            id="remark-form"
            phx-change="change_remark"
            phx-submit="submit_remark"
            class="form-card card"
          >
            <div class="form-2col">
              <.input
                id="remark-kind"
                field={@remark_form[:kind]}
                type="select"
                label="どんな声ですか"
                options={for kind <- Feedback.Remark.kinds(), do: {remark_kind_label(kind), kind}}
              />
              <div class="fieldset">
                <label class="label" for="remark-nickname">
                  ニックネーム<span class="req">（必須）</span>
                </label>
                <input
                  id="remark-nickname"
                  name={@remark_form[:nickname].name}
                  value={@remark_form[:nickname].value}
                  class="field"
                  autocomplete="nickname"
                  placeholder="例: みかん"
                  maxlength="30"
                  required
                />
              </div>
            </div>
            <div class="fieldset">
              <label class="label" for="remark-body">コメント<span class="req">（必須）</span></label>
              <textarea
                id="remark-body"
                name={@remark_form[:body].name}
                class="field"
                rows="3"
                placeholder="例: 祖母がよく使います / 意味は「すごく」に近いです"
                maxlength="500"
                required
              >{Phoenix.HTML.Form.normalize_value("textarea", @remark_form[:body].value)}</textarea>
            </div>
            <p :if={@remark_error} id="remark-error" class="note note--err" role="alert">
              <.icon name="hero-exclamation-circle" class="size-5 shrink-0" />{@remark_error}
            </p>
            <p :if={@remark_sent?} id="remark-sent" class="note note--ok" role="status">
              <.icon name="hero-check-circle" class="size-5 shrink-0" />声を載せました。上の一覧に出ています。
            </p>
            <div class="form-foot">
              <p class="help">ニックネーム付きで、すぐに公開されます。</p>
              <button type="submit" class="btn btn--primary">
                <.icon name="hero-chat-bubble-left-right" class="size-5" />
                <span class="idle">声を送る</span>
                <span class="busy">送っています…</span>
              </button>
            </div>
          </.form>
        </section>
      </article>
    </Layouts.app>
    """
  end

  attr :words, :list, required: true, doc: "{entry, region} pairs"

  defp word_grid(assigns) do
    ~H"""
    <div class="regrid">
      <.link
        :for={{e, region} <- @words}
        navigate={~p"/e/#{e.slug}"}
        class="regrid__item regrid__item--word"
      >
        <span class="regrid__name">{e.headword}</span>
        <span class="regrid__count">{Regions.full_name(region)}</span>
      </.link>
    </div>
    """
  end

  # Meanings such as 「（体が）火照る」 have no single standard word.
  defp standard_word(%{standard_lemma: lemma}) when lemma not in [nil, ""], do: lemma
  defp standard_word(%{gloss: gloss}), do: gloss

  @impl true
  def handle_event("change_remark", params, socket) do
    {:noreply,
     assign(socket, remark_form: to_form(params), remark_sent?: false, remark_error: nil)}
  end

  def handle_event("submit_remark", params, socket) do
    socket = assign(socket, :remark_form, to_form(params))

    attrs = %{
      "entry_id" => socket.assigns.entry.id,
      "kind" => params["kind"],
      "body" => params["body"],
      "author_kind" => "nickname",
      "author_nickname" => params["nickname"]
    }

    case Feedback.create_remark(attrs, socket.assigns.rate_key) do
      {:ok, _remark} ->
        {:noreply,
         socket
         |> assign(:remark_error, nil)
         |> assign(:remark_sent?, true)
         |> assign(:remark_form, to_form(%{}))
         |> assign(:remarks, Feedback.list_remarks(socket.assigns.entry.id))
         |> push_event("reset", %{id: "remark-form"})}

      {:error, :rate_limited} ->
        {:noreply, remark_failed(socket, "短時間に送信が多すぎます。1 分ほど待ってからお試しください。")}

      {:error, _changeset} ->
        {:noreply, remark_failed(socket, "ニックネームと、500 文字までのコメントを入れてください。")}
    end
  end

  @impl true
  def handle_event("report_remark", %{"id" => id}, socket) do
    Feedback.report_remark(id, socket.assigns.rate_key)

    {:noreply,
     socket
     |> put_flash(:info, "通報しました。確認します。")
     |> assign(:remarks, Feedback.list_remarks(socket.assigns.entry.id))}
  end

  def handle_event("report_entry", _params, socket) do
    %{entry: entry, rate_key: address} = socket.assigns
    Dictionary.report_entry(entry, address)
    socket = put_flash(socket, :info, "通報しました。確認します。")

    if Dictionary.get_published_by_slug(entry.slug),
      do: {:noreply, socket},
      else: {:noreply, push_navigate(socket, to: ~p"/search")}
  end

  # ---------------------------------------------------------------------------
  # Private helpers
  # ---------------------------------------------------------------------------

  # {entry, its region}, north to south. Entries may sit in more than one region: show each.
  defp same_meaning(entry) do
    for(e <- Dictionary.list_same_meaning(entry), er <- e.entry_regions, do: {e, er.region})
    |> MapData.north_to_south(&elem(&1, 1))
  end

  defp remark_failed(socket, message) do
    assign(socket, remark_error: message, remark_sent?: false)
  end

  # 例: 「なまら」は北海道の方言です。意味は「とても・かなり」。
  defp page_description(entry) do
    regions = Enum.map_join(entry.entry_regions, "・", &Regions.full_name(&1.region))
    origin = if regions == "", do: "方言です", else: "#{regions}の方言です"
    meaning = Enum.map_join(entry.senses, "、", &"「#{&1.gloss}」")

    "「#{entry.headword}」は#{origin}。" <> if(meaning == "", do: "", else: "意味は#{meaning}。")
  end

  defp json_ld(entry) do
    description =
      case entry.senses do
        [first | _] -> first.gloss
        [] -> nil
      end

    data =
      %{
        "@context" => "https://schema.org",
        "@type" => "DefinedTerm",
        "name" => entry.headword,
        "inLanguage" => "ja"
      }
      |> then(fn m ->
        if description, do: Map.put(m, "description", description), else: m
      end)

    # :html_safe — posted text such as "</script>" must not close this tag.
    ~s(<script type="application/ld+json">#{Jason.encode!(data, escape: :html_safe)}</script>)
  end
end
