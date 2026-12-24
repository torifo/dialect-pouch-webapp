defmodule DialectPouchWeb.ContributeLive do
  use DialectPouchWeb, :live_view

  alias DialectPouch.{Contributions, Regions}
  alias DialectPouchWeb.{ClientIP, MapData}

  @fields ~w(headword reading meaning region_path example nickname)

  # The region page and the map link here with `?region=`, to have it chosen already.
  @impl true
  def mount(params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "方言を投稿する")
     |> assign(:rate_key, ClientIP.from_socket(socket))
     |> assign(:region_options, region_options())
     |> assign(:status, nil)
     |> assign(:errors, [])
     |> assign(:form, %{"region_path" => params["region"]})}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      current_scope={@current_scope}
      active_tab={:contribute}
      back={~p"/"}
    >
      <div id="contribute-page" class="wrap wrap-narrow page">
        <h1 class="page-title">方言を投稿する</h1>
        <p class="help">ニックネームを入れた投稿は、そのまま公開されます。匿名の場合は、確認のうえ公開されます。</p>

        <form id="contribute-form" phx-submit="submit" class="form-card card">
          <.text_field
            name="headword"
            label="見出し語（方言）"
            form={@form}
            placeholder="例: なまら"
            maxlength="50"
            required
          />
          <div class="form-2col">
            <.text_field
              name="reading"
              label="読み（かな）"
              form={@form}
              placeholder="かなだけなら空欄でかまいません"
              maxlength="50"
            />
            <div class="fieldset">
              <label class="label" for="c-region_path">
                地域<span class="req">（必須）</span>
              </label>
              <select id="c-region_path" name="region_path" class="field" required>
                <option value="">選択してください</option>
                <option
                  :for={{label, value} <- @region_options}
                  value={value}
                  selected={@form["region_path"] == value}
                >
                  {label}
                </option>
              </select>
            </div>
          </div>
          <.text_field
            name="meaning"
            label="意味（標準語）"
            form={@form}
            placeholder="例: とても"
            maxlength="200"
            required
          />
          <.text_field
            name="example"
            label="用例"
            form={@form}
            placeholder="例: 今日はなまら寒い"
            maxlength="200"
          />
          <.text_field
            name="nickname"
            label="ニックネーム（任意）"
            form={@form}
            placeholder="匿名のときは空欄"
            autocomplete="nickname"
            maxlength="30"
          />

          <%!-- 結果はボタンのすぐ上に出す。頁の頭に出すと、押した人から見えない。 --%>
          <p :if={is_struct(@status)} id="contribute-success" class="note note--ok" role="status">
            <.icon name="hero-check-circle" class="size-5 shrink-0" />
            <span :if={@status.status == :published}>
              ありがとうございます。公開しました。<.link
                navigate={~p"/e/#{@status.slug}"}
                class="text-link"
                phx-no-format
              >「{@status.headword}」を見る</.link>
            </span>
            <span :if={@status.status == :draft}>ありがとうございます。確認のうえ公開します。</span>
          </p>
          <p :if={is_binary(@status)} id="contribute-failed" class="note note--err" role="alert">
            <.icon name="hero-exclamation-circle" class="size-5 shrink-0" />{@status}
          </p>
          <p :if={@errors != []} id="contribute-errors" class="note note--err" role="alert">
            <.icon name="hero-exclamation-circle" class="size-5 shrink-0" />
            次の項目を入力してください：{Enum.map_join(@errors, "、", &field_label/1)}
          </p>

          <div class="form-foot">
            <p class="help">「ユーザー投稿」として記録され、「真偽未確認」の印が付きます。</p>
            <button type="submit" class="btn btn--primary">
              <.icon name="hero-pencil-square" class="size-5" />
              <span class="idle">投稿する</span>
              <span class="busy">送っています…</span>
            </button>
          </div>
        </form>
      </div>
    </Layouts.app>
    """
  end

  attr :name, :string, required: true
  attr :label, :string, required: true
  attr :form, :map, required: true
  attr :required, :boolean, default: false
  attr :rest, :global, include: ~w(placeholder autocomplete maxlength)

  defp text_field(assigns) do
    ~H"""
    <div class="fieldset">
      <label class="label" for={"c-#{@name}"}>
        {@label}<span :if={@required} class="req">（必須）</span>
      </label>
      <input
        id={"c-#{@name}"}
        name={@name}
        value={@form[@name]}
        class="field"
        required={@required}
        {@rest}
      />
    </div>
    """
  end

  @impl true
  def handle_event("submit", params, socket) do
    socket = assign(socket, status: nil, errors: [], form: Map.take(params, @fields))

    case Contributions.create_submission(params, socket.assigns.rate_key) do
      {:ok, entry} ->
        # The region and nickname stay, for people with more than one word to add.
        {:noreply,
         socket
         |> assign(status: entry, form: Map.take(params, ~w(region_path nickname)))
         |> push_event("reset", %{id: "contribute-form"})}

      {:error, :rate_limited} ->
        {:noreply, assign(socket, :status, "短時間に投稿が多すぎます。1 分ほど待ってからお試しください。")}

      {:error, :invalid, fields} ->
        {:noreply, assign(socket, :errors, fields)}

      {:error, _changeset} ->
        {:noreply, assign(socket, :status, "投稿できませんでした。書いた内容を確かめて、もう一度お試しください。")}
    end
  end

  # -- helpers --------------------------------------------------------------

  defp region_options do
    roots = Regions.roots()
    prefectures = roots |> Enum.flat_map(&Regions.children/1) |> MapData.north_to_south()
    Enum.map(roots ++ prefectures, &{&1.name, &1.path})
  end

  defp field_label(:headword), do: "見出し語"
  defp field_label(:meaning), do: "意味"
  defp field_label(:region_path), do: "地域"
  defp field_label(other), do: to_string(other)
end
