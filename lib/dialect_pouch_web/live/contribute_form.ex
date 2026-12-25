defmodule DialectPouchWeb.ContributeForm do
  @moduledoc """
  The form for teaching the site a word. It goes wherever a visitor is likely to
  think of one: a region, an entry, a search without a match, or its own page.

  Assigns:

    * `rate_key` – see `DialectPouchWeb.ClientIP`
    * `given`    – what the page already knows (`"headword"`, `"meaning"`,
      `"region_path"`). These are not asked for.
    * `prefill`  – values the form starts with. The visitor can change them.

  Once a word is public, the LiveView around it is sent `{:contributed, entry}`.
  """
  use DialectPouchWeb, :live_component

  alias DialectPouch.{Contributions, Dictionary, Regions}
  alias DialectPouchWeb.MapData

  @fields ~w(headword reading meaning region_path example nickname)

  @impl true
  def update(assigns, socket) do
    given = Map.get(assigns, :given, %{})

    # The page may draw itself again while someone is typing: only the first
    # update fills in the form.
    {:ok,
     socket
     |> start_over_unless(given)
     |> assign(id: assigns.id, rate_key: assigns.rate_key, given: given)
     # Text typed before a lost connection goes back into the form with the same
     # id: never into one that asks about something else.
     |> assign(:form_id, "#{assigns.id}-form-#{:erlang.phash2(given)}")
     |> assign_new(:form, fn -> Map.get(assigns, :prefill, %{}) end)
     |> assign_new(:region_groups, fn ->
       if given["region_path"], do: [], else: region_groups()
     end)
     |> assign_new(:result, fn -> nil end)
     |> assign_new(:known, fn -> nil end)}
  end

  # Another question: what was typed belongs to the one before. The nickname stays,
  # and so does the thanks for the last word.
  defp start_over_unless(%{assigns: %{given: given}} = socket, given), do: socket

  defp start_over_unless(%{assigns: %{given: _other} = assigns} = socket, _given) do
    assign(socket,
      form: Map.take(assigns.form, ["nickname"]),
      known: nil,
      result: if(match?({:ok, _}, assigns.result), do: assigns.result)
    )
  end

  defp start_over_unless(socket, _given), do: socket

  @impl true
  def render(assigns) do
    ~H"""
    <div id={@id}>
      <form
        id={@form_id}
        phx-change="change"
        phx-submit="submit"
        phx-target={@myself}
        class="form-stack"
      >
        <.text_field
          :if={!@given["headword"]}
          id={@id}
          name="headword"
          label="ことば（方言）"
          form={@form}
          placeholder="例: なまら"
          maxlength="50"
          autocomplete="off"
          required
        />
        <.text_field
          :if={!@given["meaning"]}
          id={@id}
          name="meaning"
          label="意味（標準語）"
          form={@form}
          placeholder="例: とても"
          maxlength="200"
          autocomplete="off"
          required
        />
        <div :if={!@given["region_path"]} class="fieldset">
          <label class="label" for={"#{@id}-region_path"}>
            どこのことば<span class="req">（必須）</span>
          </label>
          <select id={"#{@id}-region_path"} name="region_path" class="field" required>
            <option value="">選んでください</option>
            {Phoenix.HTML.Form.options_for_select(@region_groups, @form["region_path"])}
          </select>
        </div>

        <p :if={@known} id={"#{@id}-known"} class="note note--info" role="status">
          <.icon name="hero-information-circle" class="size-5 shrink-0" />
          <span>
            この地域の「{@known.headword}」は、もう載っています（意味：{hd(@known.senses).gloss}）。<.link
              navigate={~p"/e/#{@known.slug}"}
              class="text-link"
              phx-no-format
            >見る</.link>
            <span :if={!@given["headword"]}>ちがう意味で使うときは、このまま「教える」を押してください。</span>
          </span>
        </p>

        <.text_field
          id={@id}
          name="nickname"
          label="ニックネーム"
          form={@form}
          placeholder="例: どさんこ"
          autocomplete="nickname"
          maxlength="30"
        >
          書くと、教えたことばがすぐに載ります（名前も出ます）。書かないときは、内容を確かめてから載せます。
        </.text_field>

        <details
          :if={!@given["headword"]}
          id={"#{@id}-more"}
          class="fold"
          phx-mounted={JS.ignore_attributes(["open"])}
        >
          <summary>読みかたと例文も書く</summary>
          <div class="form-stack">
            <.text_field
              id={@id}
              name="reading"
              label="読みかた（かな）"
              form={@form}
              placeholder="漢字があるときだけ"
              maxlength="50"
              autocomplete="off"
            />
            <.text_field
              id={@id}
              name="example"
              label="例文"
              form={@form}
              placeholder="例: 今日はなまら寒い"
              maxlength="200"
              autocomplete="off"
            />
          </div>
        </details>

        <%!-- 結果はボタンのすぐ上に出し、そこへ焦点を移す。キーボードから送った人には、
              ボタンのまわりが見えていないことがある。 --%>
        <.result :if={@result} id={@id} result={@result} />

        <div class="form-foot">
          <button type="submit" class="btn btn--primary">
            <.icon name="hero-pencil-square" class="size-5" />
            <span class="idle">教える</span>
            <span class="busy">送っています…</span>
          </button>
        </div>
      </form>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :name, :string, required: true
  attr :label, :string, required: true
  attr :form, :map, required: true
  attr :required, :boolean, default: false
  attr :rest, :global, include: ~w(placeholder autocomplete maxlength)
  slot :inner_block, doc: "a line of help under the field"

  defp text_field(assigns) do
    ~H"""
    <div class="fieldset">
      <label class="label" for={"#{@id}-#{@name}"}>
        {@label}<span :if={@required} class="req">（必須）</span>
      </label>
      <input
        id={"#{@id}-#{@name}"}
        name={@name}
        value={@form[@name]}
        class="field"
        required={@required}
        phx-debounce="400"
        aria-describedby={@inner_block != [] && "#{@id}-#{@name}-help"}
        {@rest}
      />
      <p :if={@inner_block != []} id={"#{@id}-#{@name}-help"} class="help">
        {render_slot(@inner_block)}
      </p>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :result, :any, required: true

  defp result(%{result: {:ok, _entry}} = assigns) do
    ~H"""
    <p
      id={"#{@id}-success"}
      class="note note--ok"
      role="status"
      tabindex="-1"
      phx-mounted={JS.focus()}
    >
      <.icon name="hero-check-circle" class="size-5 shrink-0" />
      <span :if={elem(@result, 1).status == :published}>
        ありがとうございます。載せました。<.link
          navigate={~p"/e/#{elem(@result, 1).slug}"}
          class="text-link"
          phx-no-format
        >「{elem(@result, 1).headword}」を見る</.link>
      </span>
      <span :if={elem(@result, 1).status == :draft}>
        ありがとうございます。受け取りました。内容を確かめてから載せます。
      </span>
    </p>
    """
  end

  defp result(assigns) do
    ~H"""
    <p
      id={"#{@id}-failed"}
      class="note note--err"
      role="alert"
      tabindex="-1"
      phx-mounted={JS.focus()}
    >
      <.icon name="hero-exclamation-circle" class="size-5 shrink-0" />{message(@result)}
    </p>
    """
  end

  defp message({:error, :rate_limited}), do: "たくさんありがとうございます。続きは、1 分ほど待ってから送ってください。"

  defp message({:error, :invalid, fields}),
    do: "まだ書いていない所があります：" <> Enum.map_join(fields, "、", &field_label/1)

  defp message({:error, :standard}), do: "標準語と同じ言い方は載せられません。その地域ならではの言い方があれば教えてください。"

  defp message({:error, :exists, entry}),
    do: "ありがとうございます。この地域の「#{entry.headword}」は、同じ意味でもう載っています。"

  defp message({:error, _changeset}), do: "送れませんでした。ことばに文字が入っているか、長すぎないかを確かめてください。"

  defp field_label(:headword), do: "ことば"
  defp field_label(:meaning), do: "意味"
  defp field_label(:region_path), do: "どこのことば"

  @impl true
  def handle_event("change", params, socket) do
    before = values(socket.assigns.form, socket)
    now = values(params, socket)
    socket = assign(socket, form: Map.take(params, @fields), result: nil)

    if word_and_region(before) == word_and_region(now),
      do: {:noreply, socket},
      else: {:noreply, assign(socket, :known, known(word_and_region(now)))}
  end

  def handle_event("submit", params, socket) do
    result =
      Contributions.create_submission(values(params, socket), socket.assigns.rate_key)

    socket = assign(socket, :result, result)

    case result do
      {:ok, entry} ->
        if entry.status == :published, do: send(self(), {:contributed, entry})

        # The region and nickname stay, for people with more than one word to add.
        {:noreply,
         socket
         |> assign(form: Map.take(params, ~w(region_path nickname)), known: nil)
         |> push_event("reset", %{id: socket.assigns.form_id})}

      _ ->
        {:noreply, assign(socket, :form, Map.take(params, @fields))}
    end
  end

  # What the page knows wins over anything sent under the same name.
  defp values(params, socket),
    do: params |> Map.take(@fields) |> Map.merge(socket.assigns.given)

  defp word_and_region(values), do: {values["headword"], values["region_path"]}

  defp known({word, region}) when word in [nil, ""] or region in [nil, ""], do: nil
  defp known({word, region}), do: Dictionary.get_in_region(String.trim(word), region)

  # [{地方, [{name, path}]}], north to south, areas right after their prefecture.
  defp region_groups do
    by_area =
      Regions.list()
      |> Enum.reject(&(&1.level == :country))
      |> MapData.north_to_south()
      |> Enum.group_by(
        &MapData.region_of(MapData.prefecture_path(&1.path)),
        &{Regions.full_name(&1), &1.path}
      )

    for %{region: area} <- MapData.regions() ++ [%{region: "そのほか"}],
        options = by_area[area],
        do: {area, options}
  end
end
