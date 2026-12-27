defmodule DialectPouchWeb.CoreComponents do
  @moduledoc "Shared UI components."
  use Phoenix.Component
  use Gettext, backend: DialectPouchWeb.Gettext

  alias DialectPouch.Regions
  alias Phoenix.LiveView.JS

  @doc """
  Renders flash notices.

  ## Examples

      <.flash kind={:info} flash={@flash} />
      <.flash
        id="welcome-back"
        kind={:info}
        phx-mounted={show("#welcome-back") |> JS.remove_attribute("hidden")}
        hidden
      >
        Welcome Back!
      </.flash>
  """
  attr :id, :string, doc: "the optional id of flash container"
  attr :flash, :map, default: %{}, doc: "the map of flash messages to display"
  attr :title, :string, default: nil
  attr :kind, :atom, values: [:info, :error], doc: "used for styling and flash lookup"
  attr :rest, :global, doc: "the arbitrary HTML attributes to add to the flash container"

  slot :inner_block, doc: "the optional inner block that renders the flash message"

  def flash(assigns) do
    assigns = assign_new(assigns, :id, fn -> "flash-#{assigns.kind}" end)

    ~H"""
    <div
      :if={msg = render_slot(@inner_block) || Phoenix.Flash.get(@flash, @kind)}
      id={@id}
      phx-click={JS.push("lv:clear-flash", value: %{key: @kind}) |> hide("##{@id}")}
      role="alert"
      class="flash"
      {@rest}
    >
      <div class={["note", if(@kind == :error, do: "note--err", else: "note--ok")]}>
        <.icon :if={@kind == :info} name="hero-information-circle" class="size-5 shrink-0" />
        <.icon :if={@kind == :error} name="hero-exclamation-circle" class="size-5 shrink-0" />
        <div class="flash__body">
          <p :if={@title}><strong>{@title}</strong></p>
          <p>{msg}</p>
        </div>
        <button type="button" class="btn btn--quiet flash__close" aria-label="閉じる">
          <.icon name="hero-x-mark" class="size-5" />
        </button>
      </div>
    </div>
    """
  end

  attr :rest, :global, include: ~w(name value disabled)
  attr :class, :any
  attr :variant, :string, values: ~w(primary)
  slot :inner_block, required: true

  def button(assigns) do
    variants = %{"primary" => "btn--primary", nil => "btn--ghost"}

    assigns =
      assign_new(assigns, :class, fn ->
        ["btn", Map.fetch!(variants, assigns[:variant])]
      end)

    ~H"""
    <button class={@class} {@rest}>
      {render_slot(@inner_block)}
    </button>
    """
  end

  @doc "A labelled form field with its error messages. `options` are for `type=\"select\"`."
  attr :id, :string, default: nil
  attr :field, Phoenix.HTML.FormField, required: true
  attr :label, :string, required: true
  attr :type, :string, default: "text", values: ~w(text email password select textarea)
  attr :options, :list, default: []

  attr :rest, :global, include: ~w(autocomplete maxlength placeholder readonly required rows)

  def input(%{field: field} = assigns) do
    errors = if Phoenix.Component.used_input?(field), do: field.errors, else: []

    assigns =
      assign(assigns,
        id: assigns.id || field.id,
        errors: Enum.map(errors, &translate_error/1),
        class: ["field", errors != [] && "field--err"]
      )

    ~H"""
    <div class="fieldset">
      <label for={@id}>
        <span class="label">{@label}</span>
        <%= case @type do %>
          <% "select" -> %>
            <select id={@id} name={@field.name} class={@class} {@rest}>
              {Phoenix.HTML.Form.options_for_select(@options, @field.value)}
            </select>
          <% "textarea" -> %>
            <textarea id={@id} name={@field.name} class={@class} {@rest}>{Phoenix.HTML.Form.normalize_value("textarea", @field.value)}</textarea>
          <% type -> %>
            <input
              type={type}
              name={@field.name}
              id={@id}
              value={Phoenix.HTML.Form.normalize_value(type, @field.value)}
              class={@class}
              {@rest}
            />
        <% end %>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  defp error(assigns) do
    ~H"""
    <p class="field-error">
      <.icon name="hero-exclamation-circle" class="size-5 shrink-0" />
      {render_slot(@inner_block)}
    </p>
    """
  end

  slot :inner_block, required: true
  slot :subtitle

  def header(assigns) do
    ~H"""
    <div>
      <h1 class="page-title">{render_slot(@inner_block)}</h1>
      <p :if={@subtitle != []} class="help">{render_slot(@subtitle)}</p>
    </div>
    """
  end

  @doc """
  Renders a [Heroicon](https://heroicons.com).

  Heroicons come in three styles – outline, solid, and mini.
  By default, the outline style is used, but solid and mini may
  be applied by using the `-solid` and `-mini` suffix.

  You can customize the size and colors of the icons by setting
  width, height, and background color classes.

  Icons are extracted from the `deps/heroicons` directory and bundled within
  your compiled app.css by the plugin in `assets/vendor/heroicons.js`.

  ## Examples

      <.icon name="hero-x-mark" />
      <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
  """
  attr :name, :string, required: true
  attr :class, :any, default: "size-4"
  attr :rest, :global

  def icon(%{name: "hero-" <> _} = assigns) do
    ~H"""
    <span class={[@name, @class]} {@rest} />
    """
  end

  def show(js \\ %JS{}, selector) do
    JS.show(js,
      to: selector,
      time: 300,
      transition:
        {"transition-all ease-out duration-300",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95",
         "opacity-100 translate-y-0 sm:scale-100"}
    )
  end

  def hide(js \\ %JS{}, selector) do
    JS.hide(js,
      to: selector,
      time: 200,
      transition:
        {"transition-all ease-in duration-200", "opacity-100 translate-y-0 sm:scale-100",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95"}
    )
  end

  @doc """
  Translates an error message using gettext.
  """
  def translate_error({msg, opts}) do
    if count = opts[:count] do
      Gettext.dngettext(DialectPouchWeb.Gettext, "errors", msg, msg, count, opts)
    else
      Gettext.dgettext(DialectPouchWeb.Gettext, "errors", msg, opts)
    end
  end

  @doc """
  Entry card shared by every list (home, search, region, convert).

  Takes a published `Entry` with its associations loaded, or a candidate map
  from `Conversion.convert_word/2`.
  """
  attr :id, :string, default: nil
  attr :entry, :map, required: true
  attr :current_region, :map, default: nil
  attr :source, :string, default: nil, doc: "source name, shown when given"

  def entry_card(assigns) do
    assigns =
      assign(assigns,
        gloss: card_gloss(assigns.entry),
        regions: card_regions(assigns.entry, assigns.current_region),
        example: card_example(assigns.entry)
      )

    ~H"""
    <.link
      id={@id}
      navigate={"/e/" <> URI.encode(@entry.slug, &URI.char_unreserved?/1)}
      data-slug={@entry.slug}
      class="entry"
    >
      <span class="entry__top">
        <span class="entry__word">{@entry.headword}</span>
        <span :if={reading = distinct_reading(@entry)} class="entry__reading">【{reading}】</span>
        <.reliability_badge provenance={@entry.provenance} compact />
      </span>
      <span class="entry__foot">
        <span class="entry__gloss">{@gloss}</span>
        <span :if={@regions != ""} class="entry__region">
          <.icon name="hero-map-pin" class="size-4" />{@regions}
        </span>
        <span :if={@example} class="entry__more">
          <.icon name="hero-chat-bubble-left" class="size-4" />{@example}
        </span>
        <span :if={@source} class="entry__more">出典: {@source}</span>
      </span>
    </.link>
    """
  end

  defp card_gloss(%{gloss: gloss}), do: gloss
  defp card_gloss(%{senses: senses}), do: List.first(senses) && hd(senses).gloss

  defp card_regions(%{regions: names}, _current), do: Enum.join(names, "・")

  defp card_regions(%{entry_regions: links}, current) do
    for %{region: region} <- links, is_nil(current) or region.id != current.id do
      if current && region.parent_id == current.id,
        do: region.name,
        else: Regions.full_name(region)
    end
    |> Enum.join("・")
  end

  defp card_example(%{examples: [example | _]}), do: example.text
  defp card_example(_entry), do: nil

  @doc "The reading, or nil when it only repeats the headword (「なまら【なまら】」)."
  def distinct_reading(%{headword: headword, reading: reading}) do
    if reading not in [nil, "", headword], do: reading
  end

  @doc """
  「確定」, 「ユーザー投稿・未確認」 or 「真偽未確認」. Entries without provenance count as
  unconfirmed.
  """
  attr :provenance, :any, required: true
  attr :compact, :boolean, default: false

  def reliability_badge(%{provenance: %{kind: :user}} = assigns) do
    ~H|<span class="badge badge--user">ユーザー投稿・未確認</span>|
  end

  def reliability_badge(assigns) do
    ~H"""
    <span :if={@provenance && @provenance.reliability == :verified} class="badge badge--verified">
      <.icon name="hero-check" class="size-3" />確定
    </span>
    <span
      :if={!@compact && (!@provenance || @provenance.reliability != :verified)}
      class="badge badge--unverified"
    >
      真偽未確認
    </span>
    """
  end

  @doc "Puts the entries of a list page into the `:entries` stream, with what `list_note/1` and `more/1` need."
  def stream_entries(socket, entries) do
    socket
    |> assign(:shown, length(entries))
    |> assign(:has_sources?, Enum.any?(entries, &(&1.provenance && &1.provenance.kind != :user)))
    |> Phoenix.LiveView.stream(:entries, entries, reset: true, dom_id: &"entry-row-#{&1.slug}")
  end

  @doc "Said once above a list, instead of a badge on every card."
  def list_note(assigns) do
    ~H"""
    <p class="help list-note">どれも出典のあることばです。正しいかは、まだ確かめていません。</p>
    """
  end

  @max_entries 10_000

  @doc "How many entries to show: `?n=` in steps of `step`, so that going back finds the list as it was."
  def page_limit(%{"n" => n}, step) when is_binary(n) and byte_size(n) <= 5 do
    case Integer.parse(n) do
      {limit, ""} when limit in 1..@max_entries and rem(limit, step) == 0 -> limit
      _ -> step
    end
  end

  def page_limit(_, step), do: step

  @doc "Link that shows the next `step` entries."
  attr :id, :string, required: true
  attr :limit, :integer, required: true
  attr :step, :integer, required: true
  attr :remaining, :integer, default: nil
  attr :path, :any, required: true

  def more(assigns) do
    next = assigns.limit + assigns.step
    show? = next <= @max_entries and (is_nil(assigns.remaining) or assigns.remaining > 0)
    assigns = assign(assigns, :next, if(show?, do: assigns.path.(next)))

    ~H"""
    <.link
      :if={@next}
      id={@id}
      patch={@next}
      replace
      class="btn btn--ghost more"
    >
      もっと見る{if @remaining, do: "（残り#{@remaining}件）"}
    </.link>
    """
  end

  @doc "What a remark says about its entry, as shown to visitors and curators."
  def remark_kind_label(:in_use), do: "いまも使う"
  def remark_kind_label(:obsolete), do: "もう使わない"
  def remark_kind_label(:meaning), do: "意味が違う"
  def remark_kind_label(:reading), do: "読みが違う"
  def remark_kind_label(:region), do: "地域が違う"
  def remark_kind_label(:other), do: "その他"

  @doc """
  An invitation to teach the site a word: a line that opens the form in place. The
  line is the button's label, so it has to make sense on its own.
  """
  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :action, :string, required: true
  slot :inner_block, required: true

  def teach(assigns) do
    ~H"""
    <details id={@id} class="teach" phx-mounted={JS.ignore_attributes(["open"])}>
      <summary class="teach__ask">
        <%!-- id に文を入れるのは、問いが替わったときに作り直して、動きを見せるため --%>
        <span id={"#{@id}-title-#{:erlang.phash2(@title)}"} class="teach__title">{@title}</span>
        <span class="btn btn--ghost">
          <.icon name="hero-plus" class="teach__plus size-5" />
          <span class="teach__open">{@action}</span>
          <span class="teach__close max-md:sr-only">閉じる</span>
        </span>
      </summary>
      <div class="teach__body">{render_slot(@inner_block)}</div>
    </details>
    """
  end

  @doc "Search box with its icon. Sits in a `.searchbar` form next to the submit button."
  attr :id, :string, required: true
  attr :value, :string, default: nil
  attr :rest, :global

  def search_field(assigns) do
    ~H"""
    <div class="searchbar__field">
      <.icon name="hero-magnifying-glass" class="size-5" />
      <input
        id={@id}
        class="field"
        type="search"
        name="q"
        value={@value}
        aria-label="方言・読み・意味で検索"
        placeholder="例: なまら、とても"
        autocomplete="off"
        enterkeyhint="search"
        {@rest}
      />
    </div>
    """
  end

  @doc "Ready-made searches, for people who do not have a word in mind."
  def sample_searches(assigns) do
    ~H"""
    <div class="picks">
      <span class="picks__label">たとえば</span>
      <.link
        :for={word <- ~w(なまら めんそーれ とても かわいい 大阪弁)}
        navigate={"/search?q=" <> URI.encode_www_form(word)}
        class="pick"
      >
        {word}
      </.link>
    </div>
    """
  end

  @doc """
  Japan tile map. Every prefecture with entries links to its region page;
  the rest invite the visitor to post the first word.
  """
  attr :tiles, :list, required: true
  attr :regions, :list, required: true

  def japan_map(assigns) do
    ~H"""
    <div class="jmap">
      <div class="jmap__board">
        <%!-- 地図の左上は海で空くので、読み方と色の見分けをそこに置く --%>
        <div class="jmap__about">
          <p>
            地名を押すと、その地域の方言が見られます。色が濃いほど、ことばの数が多い地域です。<span :if={Enum.any?(@tiles, &(&1.count == 0))}>点線の地域は、最初のことばを待っています。</span>
          </p>
          <p class="jmap__key">
            <span :for={r <- @regions}><i style={"background:#{r.color}"}></i>{r.region}</span>
          </p>
        </div>
        <%= for t <- @tiles do %>
          <.link
            :if={t.count > 0}
            navigate={"/r/" <> t.path}
            class="jtile"
            style={"grid-column:#{t.col};grid-row:#{t.row};#{t.heat}"}
            aria-label={"#{t.name} #{t.count}件"}
          >
            <span class="jtile__name">{t.name}</span>
            <span class="jtile__count">{t.count}</span>
          </.link>
          <.link
            :if={t.count == 0}
            navigate={"/contribute?region=" <> t.path}
            class="jtile jtile--none"
            style={"grid-column:#{t.col};grid-row:#{t.row}"}
            aria-label={"#{t.name} まだ0件。ことばを教える"}
          >
            <span class="jtile__name">{t.name}</span>
            <span class="jtile__count">0</span>
          </.link>
        <% end %>
      </div>
    </div>
    """
  end
end
