defmodule DialectPouchWeb.CoreComponents do
  @moduledoc """
  Provides core UI components.

  At first glance, this module may seem daunting, but its goal is to provide
  core building blocks for your application, such as tables, forms, and
  inputs. The components consist mostly of markup and are well-documented
  with doc strings and declarative assigns. You may customize and style
  them in any way you want, based on your application growth and needs.

  The foundation for styling is Tailwind CSS, a utility-first CSS framework,
  augmented with daisyUI, a Tailwind CSS plugin that provides UI components
  and themes. Here are useful references:

    * [daisyUI](https://daisyui.com/docs/intro/) - a good place to get
      started and see the available components.

    * [Tailwind CSS](https://tailwindcss.com) - the foundational framework
      we build on. You will use it for layout, sizing, flexbox, grid, and
      spacing.

    * [Heroicons](https://heroicons.com) - see `icon/1` for usage.

    * [Phoenix.Component](https://hexdocs.pm/phoenix_live_view/Phoenix.Component.html) -
      the component system used by Phoenix. Some components, such as `<.link>`
      and `<.form>`, are defined there.

  """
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

  @doc """
  Renders a button with navigation support.

  ## Examples

      <.button>Send!</.button>
      <.button phx-click="go" variant="primary">Send!</.button>
      <.button navigate={~p"/"}>Home</.button>
  """
  attr :rest, :global, include: ~w(href navigate patch method download name value disabled)
  attr :class, :any
  attr :variant, :string, values: ~w(primary)
  slot :inner_block, required: true

  def button(%{rest: rest} = assigns) do
    variants = %{"primary" => "btn--primary", nil => "btn--ghost"}

    assigns =
      assign_new(assigns, :class, fn ->
        ["btn", Map.fetch!(variants, assigns[:variant])]
      end)

    if rest[:href] || rest[:navigate] || rest[:patch] do
      ~H"""
      <.link class={@class} {@rest}>
        {render_slot(@inner_block)}
      </.link>
      """
    else
      ~H"""
      <button class={@class} {@rest}>
        {render_slot(@inner_block)}
      </button>
      """
    end
  end

  @doc """
  Renders an input with label and error messages.

  A `Phoenix.HTML.FormField` may be passed as argument,
  which is used to retrieve the input name, id, and values.
  Otherwise all attributes may be passed explicitly.

  ## Types

  This function accepts all HTML input types, considering that:

    * You may also set `type="select"` to render a `<select>` tag

    * `type="checkbox"` is used exclusively to render boolean values

    * For live file uploads, see `Phoenix.Component.live_file_input/1`

  See https://developer.mozilla.org/en-US/docs/Web/HTML/Element/input
  for more information. Unsupported types, such as radio, are best
  written directly in your templates.

  ## Examples

  ```heex
  <.input field={@form[:email]} type="email" />
  <.input name="my-input" errors={["oh no!"]} />
  ```

  ## Select type

  When using `type="select"`, you must pass the `options` and optionally
  a `value` to mark which option should be preselected.

  ```heex
  <.input field={@form[:user_type]} type="select" options={["Admin": "admin", "User": "user"]} />
  ```

  For more information on what kind of data can be passed to `options` see
  [`options_for_select`](https://hexdocs.pm/phoenix_html/Phoenix.HTML.Form.html#options_for_select/2).
  """
  attr :id, :any, default: nil
  attr :name, :any
  attr :label, :string, default: nil
  attr :value, :any

  attr :type, :string,
    default: "text",
    values: ~w(checkbox color date datetime-local email file month number password
               search select tel text textarea time url week hidden)

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :errors, :list, default: []
  attr :checked, :boolean, doc: "the checked flag for checkbox inputs"
  attr :prompt, :string, default: nil, doc: "the prompt for select inputs"
  attr :options, :list, doc: "the options to pass to Phoenix.HTML.Form.options_for_select/2"
  attr :multiple, :boolean, default: false, doc: "the multiple flag for select inputs"
  attr :class, :any, default: nil, doc: "the input class to use over defaults"
  attr :error_class, :any, default: nil, doc: "the input error class to use over defaults"

  attr :rest, :global,
    include: ~w(accept autocomplete capture cols disabled form list max maxlength min minlength
                multiple pattern placeholder readonly required rows size step)

  def input(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    errors = if Phoenix.Component.used_input?(field), do: field.errors, else: []

    assigns
    |> assign(field: nil, id: assigns.id || field.id)
    |> assign(:errors, Enum.map(errors, &translate_error(&1)))
    |> assign_new(:name, fn -> if assigns.multiple, do: field.name <> "[]", else: field.name end)
    |> assign_new(:value, fn -> field.value end)
    |> input()
  end

  def input(%{type: "hidden"} = assigns) do
    ~H"""
    <input type="hidden" id={@id} name={@name} value={@value} {@rest} />
    """
  end

  def input(%{type: "checkbox"} = assigns) do
    assigns =
      assign_new(assigns, :checked, fn ->
        Phoenix.HTML.Form.normalize_value("checkbox", assigns[:value])
      end)

    ~H"""
    <div class="fieldset">
      <label for={@id}>
        <input
          type="hidden"
          name={@name}
          value="false"
          disabled={@rest[:disabled]}
          form={@rest[:form]}
        />
        <span class="label">
          <input
            type="checkbox"
            id={@id}
            name={@name}
            value="true"
            checked={@checked}
            class={@class || "checkbox checkbox-sm"}
            {@rest}
          />{@label}
        </span>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  def input(%{type: "select"} = assigns) do
    ~H"""
    <div class="fieldset">
      <label for={@id}>
        <span :if={@label} class="label">{@label}</span>
        <select
          id={@id}
          name={@name}
          class={[@class || "field", @errors != [] && (@error_class || "field--err")]}
          multiple={@multiple}
          {@rest}
        >
          <option :if={@prompt} value="">{@prompt}</option>
          {Phoenix.HTML.Form.options_for_select(@options, @value)}
        </select>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  def input(%{type: "textarea"} = assigns) do
    ~H"""
    <div class="fieldset">
      <label for={@id}>
        <span :if={@label} class="label">{@label}</span>
        <textarea
          id={@id}
          name={@name}
          class={[
            @class || "field",
            @errors != [] && (@error_class || "field--err")
          ]}
          {@rest}
        >{Phoenix.HTML.Form.normalize_value("textarea", @value)}</textarea>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  # All other inputs text, datetime-local, url, password, etc. are handled here...
  def input(assigns) do
    ~H"""
    <div class="fieldset">
      <label for={@id}>
        <span :if={@label} class="label">{@label}</span>
        <input
          type={@type}
          name={@name}
          id={@id}
          value={Phoenix.HTML.Form.normalize_value(@type, @value)}
          class={[
            @class || "field",
            @errors != [] && (@error_class || "field--err")
          ]}
          {@rest}
        />
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  # Helper used by inputs to generate form errors
  defp error(assigns) do
    ~H"""
    <p class="field-error">
      <.icon name="hero-exclamation-circle" class="size-5 shrink-0" />
      {render_slot(@inner_block)}
    </p>
    """
  end

  @doc """
  Renders a header with title.
  """
  slot :inner_block, required: true
  slot :subtitle
  slot :actions

  def header(assigns) do
    ~H"""
    <div class={[@actions != [] && "flex items-center justify-between gap-6"]}>
      <div>
        <h1 class="page-title">
          {render_slot(@inner_block)}
        </h1>
        <p :if={@subtitle != []} class="help">
          {render_slot(@subtitle)}
        </p>
      </div>
      <div class="flex-none">{render_slot(@actions)}</div>
    </div>
    """
  end

  @doc """
  Renders a table with generic styling.

  ## Examples

      <.table id="users" rows={@users}>
        <:col :let={user} label="id">{user.id}</:col>
        <:col :let={user} label="username">{user.username}</:col>
      </.table>
  """
  attr :id, :string, required: true
  attr :rows, :list, required: true
  attr :row_id, :any, default: nil, doc: "the function for generating the row id"
  attr :row_click, :any, default: nil, doc: "the function for handling phx-click on each row"

  attr :row_item, :any,
    default: &Function.identity/1,
    doc: "the function for mapping each row before calling the :col and :action slots"

  slot :col, required: true do
    attr :label, :string
  end

  slot :action, doc: "the slot for showing user actions in the last table column"

  def table(assigns) do
    assigns =
      with %{rows: %Phoenix.LiveView.LiveStream{}} <- assigns do
        assign(assigns, row_id: assigns.row_id || fn {id, _item} -> id end)
      end

    ~H"""
    <table class="table table-zebra">
      <thead>
        <tr>
          <th :for={col <- @col}>{col[:label]}</th>
          <th :if={@action != []}>
            <span class="sr-only">{gettext("Actions")}</span>
          </th>
        </tr>
      </thead>
      <tbody id={@id} phx-update={is_struct(@rows, Phoenix.LiveView.LiveStream) && "stream"}>
        <tr :for={row <- @rows} id={@row_id && @row_id.(row)}>
          <td
            :for={col <- @col}
            phx-click={@row_click && @row_click.(row)}
            class={@row_click && "hover:cursor-pointer"}
          >
            {render_slot(col, @row_item.(row))}
          </td>
          <td :if={@action != []} class="w-0 font-semibold">
            <div class="flex gap-4">
              <%= for action <- @action do %>
                {render_slot(action, @row_item.(row))}
              <% end %>
            </div>
          </td>
        </tr>
      </tbody>
    </table>
    """
  end

  @doc """
  Renders a data list.

  ## Examples

      <.list>
        <:item title="Title">{@post.title}</:item>
        <:item title="Views">{@post.views}</:item>
      </.list>
  """
  slot :item, required: true do
    attr :title, :string, required: true
  end

  def list(assigns) do
    ~H"""
    <ul class="list">
      <li :for={item <- @item} class="list-row">
        <div class="list-col-grow">
          <div class="font-bold">{item.title}</div>
          <div>{render_slot(item)}</div>
        </div>
      </li>
    </ul>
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

  ## JS Commands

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
    # When using gettext, we typically pass the strings we want
    # to translate as a static argument:
    #
    #     # Translate the number of files with plural rules
    #     dngettext("errors", "1 file", "%{count} files", count)
    #
    # However the error messages in our forms and APIs are generated
    # dynamically, so we need to translate them by calling Gettext
    # with our gettext backend as first argument. Translations are
    # available in the errors.po file (as we use the "errors" domain).
    if count = opts[:count] do
      Gettext.dngettext(DialectPouchWeb.Gettext, "errors", msg, msg, count, opts)
    else
      Gettext.dgettext(DialectPouchWeb.Gettext, "errors", msg, opts)
    end
  end

  @doc """
  Translates the errors for a field from a keyword list of errors.
  """
  def translate_errors(errors, field) when is_list(errors) do
    for {^field, {msg, opts}} <- errors, do: translate_error({msg, opts})
  end

  @doc """
  Entry card shared by every list (home, search, region, convert).

  Takes a published `Entry` with its associations loaded, or a candidate map
  from `Conversion.convert_word/2`.
  """
  attr :id, :string, default: nil
  attr :entry, :map, required: true
  attr :source, :string, default: nil, doc: "source name, shown when given"

  def entry_card(assigns) do
    assigns =
      assign(assigns,
        gloss: card_gloss(assigns.entry),
        regions: card_regions(assigns.entry),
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
        <.reliability_badge provenance={@entry.provenance} />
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

  defp card_regions(%{regions: names}), do: Enum.join(names, "・")

  defp card_regions(%{entry_regions: links}),
    do: Enum.map_join(links, "・", &Regions.full_name(&1.region))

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

  def reliability_badge(%{provenance: %{kind: :user}} = assigns) do
    ~H|<span class="badge badge--user">ユーザー投稿・未確認</span>|
  end

  def reliability_badge(assigns) do
    ~H"""
    <span :if={@provenance && @provenance.reliability == :verified} class="badge badge--verified">
      <.icon name="hero-check" class="size-3" />確定
    </span>
    <span
      :if={!@provenance || @provenance.reliability != :verified}
      class="badge badge--unverified"
    >
      真偽未確認
    </span>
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
          <span class="teach__close">閉じる</span>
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
