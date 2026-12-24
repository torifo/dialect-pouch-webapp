defmodule DialectPouchWeb.AdminLive.Confirmation do
  use DialectPouchWeb, :live_view

  alias DialectPouch.Accounts

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="wrap wrap-narrow page">
        <.header>
          ようこそ
          <:subtitle>{@admin.email}</:subtitle>
        </.header>

        <.form
          :if={!@admin.confirmed_at}
          for={@form}
          id="confirmation_form"
          phx-mounted={JS.focus_first()}
          phx-submit="submit"
          action={~p"/admins/log-in?_action=confirmed"}
          phx-trigger-action={@trigger_submit}
          class="form-card card"
        >
          <input type="hidden" name={@form[:token].name} value={@form[:token].value} />
          <.button
            variant="primary"
            name={@form[:remember_me].name}
            value="true"
            phx-disable-with="確認しています…"
          >
            登録を終えてログイン
          </.button>
          <.button phx-disable-with="確認しています…">今回だけログイン</.button>
        </.form>

        <.form
          :if={@admin.confirmed_at}
          for={@form}
          id="login_form"
          phx-submit="submit"
          phx-mounted={JS.focus_first()}
          action={~p"/admins/log-in"}
          phx-trigger-action={@trigger_submit}
          class="form-card card"
        >
          <input type="hidden" name={@form[:token].name} value={@form[:token].value} />
          <%= if @current_scope do %>
            <.button variant="primary" phx-disable-with="ログインしています…">
              ログイン
            </.button>
          <% else %>
            <.button
              variant="primary"
              name={@form[:remember_me].name}
              value="true"
              phx-disable-with="ログインしています…"
            >
              ログイン（この端末に残す）
            </.button>
            <.button phx-disable-with="ログインしています…">今回だけログイン</.button>
          <% end %>
        </.form>

        <p :if={!@admin.confirmed_at} class="help">
          パスワードでログインしたい方は、あとで「アカウントの設定」から決められます。
        </p>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"token" => token}, _session, socket) do
    if admin = Accounts.get_admin_by_magic_link_token(token) do
      form = to_form(%{"token" => token}, as: "admin")

      {:ok, assign(socket, page_title: "ようこそ", admin: admin, form: form, trigger_submit: false),
       temporary_assigns: [form: nil]}
    else
      {:ok,
       socket
       |> put_flash(:error, "ログイン用のリンクが正しくないか、期限が切れています。")
       |> push_navigate(to: ~p"/admins/log-in")}
    end
  end

  @impl true
  def handle_event("submit", %{"admin" => params}, socket) do
    {:noreply, assign(socket, form: to_form(params, as: "admin"), trigger_submit: true)}
  end
end
