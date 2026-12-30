defmodule DialectPouchWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use DialectPouchWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://hexdocs.pm/phoenix/scopes.html)"

  attr :active_tab, :atom,
    default: nil,
    doc: "current section: :home | :search | :regions | :convert | :contribute"

  attr :back, :string,
    default: nil,
    doc:
      "on detail screens, where the phone's back arrow leads when there is no page to return to"

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <div class="app">
      <a href="#main" class="skip">本文へ</a>
      <header class="nav">
        <div class="wrap nav__inner">
          <.link :if={@back} href={@back} data-back class="nav__icon sp-only" aria-label="戻る">
            <.icon name="hero-arrow-left" class="size-5" />
          </.link>
          <.link href={~p"/"} class="brand">
            <.brand_mark />
            <span class="brand__name">
              <span class="brand__ja">方言ポーチ</span>
              <span class="brand__en pc-only">dialect-pouch</span>
            </span>
          </.link>
          <nav class="nav__links pc-only" aria-label="メニュー">
            <.link
              :for={
                {tab, path, label} <- [
                  {:search, ~p"/search", "検索"},
                  {:regions, ~p"/regions", "地域から探す"},
                  {:convert, ~p"/convert", "変換"},
                  {:contribute, ~p"/contribute", "教える"}
                ]
              }
              navigate={path}
              class="nav__link"
              aria-current={@active_tab == tab && "page"}
            >
              {label}
            </.link>
            <.link href={~p"/#howto"} class="nav__link">使い方</.link>
          </nav>
          <div class="nav__icons sp-only">
            <.link href={~p"/#howto"} class="nav__icon" aria-label="使い方">
              <.icon name="hero-question-mark-circle" class="size-5" />
            </.link>
            <.link navigate={~p"/search"} class="nav__icon" aria-label="方言を検索">
              <.icon name="hero-magnifying-glass" class="size-5" />
            </.link>
          </div>
        </div>
      </header>

      <main id="main" tabindex="-1">
        {render_slot(@inner_block)}
      </main>

      <.app_footer current_scope={@current_scope} />

      <%!-- 画面の下の切り替え（スマホだけ） --%>
      <nav class="m-tabs sp-only" aria-label="画面の切り替え">
        <.link href={~p"/"} class="m-tab" aria-current={@active_tab == :home && "page"}>
          <.icon name="hero-book-open" class="size-6" />ホーム
        </.link>
        <.link
          :for={
            {tab, path, icon, label} <- [
              {:search, ~p"/search", "hero-magnifying-glass", "検索"},
              {:regions, ~p"/regions", "hero-map", "地域"},
              {:convert, ~p"/convert", "hero-arrows-right-left", "変換"},
              {:contribute, ~p"/contribute", "hero-pencil-square", "教える"}
            ]
          }
          navigate={path}
          class="m-tab"
          aria-current={@active_tab == tab && "page"}
        >
          <.icon name={icon} class="size-6" />{label}
        </.link>
      </nav>
    </div>

    <.flash_group flash={@flash} />
    """
  end

  @site_description "47 都道府県の方言を、出典つきで調べられる無料の方言辞典。約 1 万語を、ことばの検索と地域ごとの一覧から引けます。標準語のことばや文章を、各地の方言に変換することもできます。"

  @doc "Page title for link previews, e.g. 「なまら · 方言ポーチ」."
  def share_title(%{page_title: title}) when is_binary(title), do: title <> " · 方言ポーチ"
  def share_title(_assigns), do: "方言ポーチ"

  @doc "Page description for search results and link previews."
  def description(assigns), do: assigns[:page_description] || @site_description

  @doc "Brand drawstring-pouch mark."
  def brand_mark(assigns) do
    ~H"""
    <svg class="brand__mark" width="34" height="34" viewBox="0 0 40 40" fill="none" aria-hidden="true">
      <!-- bag body -->
      <path
        fill="var(--color-brand-primary)"
        d="M14 13 C8 15 6 21 6.5 26 C7 32 13 36.5 20 36.5 C27 36.5 33 32 33.5 26 C34 21 32 15 26 13 Z"
      />
      <!-- gathered top -->
      <path
        fill="var(--color-brand-primary)"
        d="M15.5 13 C13.5 9.5 16 7.7 18.2 7.7 C19.1 7.7 19.4 8.7 20 8.7 C20.6 8.7 20.9 7.7 21.8 7.7 C24 7.7 26.5 9.5 24.5 13 Z"
      />
      <!-- cinch band -->
      <rect x="12.5" y="11.6" width="15" height="3.6" rx="1.8" fill="var(--color-brand-primary-dark)" />
      <!-- drawstrings -->
      <g
        fill="none"
        stroke="var(--color-accent-info-bright)"
        stroke-width="1.5"
        stroke-linecap="round"
      >
        <path d="M14 13.6 C10.8 12.5 9 14.2 9.9 16.4 C10.5 17.9 12.9 17.9 13.5 16.2" />
        <path d="M26 13.6 C29.2 12.5 31 14.2 30.1 16.4 C29.5 17.9 27.1 17.9 26.5 16.2" />
      </g>
      <!-- knot -->
      <circle cx="20" cy="13.4" r="1.3" fill="var(--color-accent-info-bright)" />
    </svg>
    """
  end

  @doc "Site footer. The curator's account links live here, out of visitors' way."
  attr :current_scope, :map, default: nil

  def app_footer(assigns) do
    ~H"""
    <footer class="footer">
      <div class="wrap footer__inner">
        <div class="footer__about">
          <p class="brand">
            <.brand_mark />
            <span class="brand__ja">方言ポーチ</span>
          </p>
          <p>{description(%{})}</p>
        </div>
        <nav aria-labelledby="footer-find" class="pc-only">
          <h2 id="footer-find">さがす</h2>
          <ul>
            <li><.link navigate={~p"/search"}>方言を検索</.link></li>
            <li><.link navigate={~p"/regions"}>地域から探す</.link></li>
            <li><.link navigate={~p"/convert"}>標準語を変換</.link></li>
          </ul>
        </nav>
        <nav aria-labelledby="footer-join">
          <h2 id="footer-join">参加する</h2>
          <ul>
            <li><.link navigate={~p"/contribute"}>方言を教える</.link></li>
          </ul>
        </nav>
        <nav aria-labelledby="footer-staff">
          <h2 id="footer-staff">運営</h2>
          <ul :if={@current_scope}>
            <li>{@current_scope.admin.email}</li>
            <li><.link href={~p"/admin/moderation"}>投稿の確認</.link></li>
            <li><.link href={~p"/admins/settings"}>アカウントの設定</.link></li>
            <li><.link href={~p"/admins/log-out"} method="delete">ログアウト</.link></li>
          </ul>
          <ul :if={!@current_scope}>
            <li><.link href={~p"/admins/log-in"}>運営のログイン</.link></li>
          </ul>
        </nav>
      </div>
      <div class="wrap footer__bar">
        <span>© 2026 dialect-pouch</span>
        <span>方言のデータは、ことばごとの出典に従います（大半は CC BY-SA 4.0）</span>
      </div>
    </footer>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title="通信が切れました"
        phx-disconnected={connection_lost(".phx-client-error #client-error")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        つながりしだい、自動で元に戻ります。
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title="うまく表示できませんでした"
        phx-disconnected={connection_lost(".phx-server-error #server-error")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        自動でつなぎ直しています。変わらないときは、頁を読み込み直してください。
      </.flash>
    </div>
    """
  end

  # Scoped to the selector, so only the message that matches the failure shows up.
  defp connection_lost(selector) do
    show(selector) |> JS.remove_attribute("hidden", to: selector)
  end
end
