defmodule DialectPouchWeb.AdminLive.Moderation do
  @moduledoc """
  Everything a curator has to look at: entries waiting for approval (`:draft`),
  user posts that are already public, and reported remarks. Mounted behind
  `:require_authenticated_admin`.
  """
  use DialectPouchWeb, :live_view

  alias DialectPouch.Dictionary
  alias DialectPouch.Feedback
  alias DialectPouch.Regions

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(:page_title, "投稿の確認") |> load()}
  end

  @impl true
  def handle_event(action, %{"id" => id}, socket)
      when action in ["approve", "reject", "withdraw"] do
    entries = if action == "withdraw", do: socket.assigns.posts, else: socket.assigns.pending

    result =
      case Enum.find(entries, &(to_string(&1.id) == id)) do
        nil -> {:error, :stale}
        entry when action == "approve" -> Dictionary.publish_entry(entry)
        entry -> Dictionary.reject_entry(entry)
      end

    socket =
      case result do
        {:ok, %{status: :published}} -> put_flash(socket, :info, "承認して公開しました")
        {:ok, %{status: :rejected}} -> put_flash(socket, :info, "非公開にしました（削除はしていません）")
        {:error, :duplicate} -> put_flash(socket, :error, "もう同じことばが載っています")
        {:error, :stale} -> put_flash(socket, :error, "この投稿は、ほかの画面で処理されています")
      end

    {:noreply, load(socket)}
  end

  def handle_event("hide_remark", %{"id" => id}, socket) do
    {:ok, _} = Feedback.hide_remark(id)
    {:noreply, socket |> put_flash(:info, "声を非表示にしました") |> load()}
  end

  def handle_event("unhide_remark", %{"id" => id}, socket) do
    {:ok, _} = Feedback.unhide_remark(id)
    {:noreply, socket |> put_flash(:info, "声を表示に戻しました") |> load()}
  end

  defp load(socket) do
    assign(socket,
      pending: Dictionary.list_pending(),
      posts: Dictionary.list_user_posts(),
      reported: Feedback.list_reported()
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div id="moderation-page" class="wrap wrap-narrow page">
        <h1 class="page-title">投稿の確認</h1>
        <p class="help">3 か所から通報された投稿と声は、自動で公開が止まります。どれも削除はしません。</p>

        <section class="area">
          <h2 class="area__name">公開を待っている投稿</h2>
          <p class="help">匿名の投稿と、通報で公開が止まった投稿です。</p>
          <p :if={@pending == []} id="moderation-empty" class="empty">いまはありません。</p>
          <ul id="moderation-list" class="card-grid">
            <.post :for={entry <- @pending} id={"pending-#{entry.id}"} entry={entry}>
              <button
                id={"approve-#{entry.id}"}
                phx-click="approve"
                phx-value-id={entry.id}
                data-confirm="この投稿を公開しますか？"
                class="btn btn--primary"
              >
                承認して公開
              </button>
              <button
                id={"reject-#{entry.id}"}
                phx-click="reject"
                phx-value-id={entry.id}
                data-confirm="この投稿を却下しますか？（非公開のまま残ります）"
                class="btn btn--ghost"
              >
                却下
              </button>
            </.post>
          </ul>
        </section>

        <section class="area">
          <h2 class="area__name">公開中のユーザー投稿</h2>
          <p class="help">ニックネーム付きの投稿は、確認なしで公開されています。通報の多い順、新しい順です。</p>
          <p :if={@posts == []} class="empty">いまはありません。</p>
          <ul id="user-posts" class="card-grid">
            <.post :for={entry <- @posts} id={"post-#{entry.id}"} entry={entry}>
              <button
                id={"withdraw-#{entry.id}"}
                phx-click="withdraw"
                phx-value-id={entry.id}
                data-confirm="この投稿を非公開にしますか？"
                class="btn btn--ghost"
              >
                非公開にする
              </button>
            </.post>
          </ul>
        </section>

        <section class="area">
          <h2 class="area__name">通報された声</h2>
          <p :if={@reported == []} class="empty">いまはありません。</p>
          <ul class="card-grid">
            <li :for={r <- @reported} id={"reported-#{r.id}"} class="card remark">
              <div class="row">
                <span class="badge badge--user">{remark_kind_label(r.kind)}</span>
                <span class="help">
                  — {r.author_nickname} / {length(r.reporters)} か所から通報 / {r.entry.headword}
                </span>
              </div>
              <p>{r.body}</p>
              <div class="row">
                <button
                  :if={r.status == :visible}
                  id={"hide-remark-#{r.id}"}
                  phx-click="hide_remark"
                  phx-value-id={r.id}
                  data-confirm="この声を非表示にしますか？"
                  class="btn btn--ghost"
                >
                  非表示にする
                </button>
                <button
                  :if={r.status == :hidden}
                  id={"unhide-remark-#{r.id}"}
                  phx-click="unhide_remark"
                  phx-value-id={r.id}
                  class="btn btn--ghost"
                >
                  表示に戻す
                </button>
              </div>
            </li>
          </ul>
        </section>
      </div>
    </Layouts.app>
    """
  end

  attr :id, :string, required: true
  attr :entry, :map, required: true
  slot :inner_block, required: true

  # Shows everything the public page would, so nothing goes public unread.
  defp post(assigns) do
    ~H"""
    <li id={@id} class="card remark">
      <div class="row">
        <span class="entry__word">{@entry.headword}</span>
        <span :if={reading = distinct_reading(@entry)} class="entry__reading">【{reading}】</span>
        <span :if={@entry.reporters != []} class="badge badge--unverified">
          {length(@entry.reporters)} か所から通報
        </span>
      </div>
      <p :for={sense <- @entry.senses}>{sense.gloss}</p>
      <p :for={example <- @entry.examples}>用例：{example.text}</p>
      <p class="help">
        {Enum.map_join(@entry.entry_regions, "・", &Regions.full_name(&1.region))} — {@entry.provenance.observed_author ||
          "匿名"}
      </p>
      <div class="row">{render_slot(@inner_block)}</div>
    </li>
    """
  end
end
