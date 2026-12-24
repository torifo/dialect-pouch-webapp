defmodule DialectPouchWeb.AdminLive.Login do
  use DialectPouchWeb, :live_view

  alias DialectPouch.{Accounts, Mailer}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="wrap wrap-narrow page">
        <.header>
          運営のログイン
          <:subtitle>
            <%= if @current_scope do %>
              大事な設定を変えるため、もう一度ログインしてください。
            <% else %>
              方言を見る・投稿するだけなら、ログインはいりません。
            <% end %>
          </:subtitle>
        </.header>

        <p :if={dev_mailbox?()} class="note note--ok">
          <span>
            手元の環境ではメールを送りません。中身は<.link href="/dev/mailbox" class="text-link" phx-no-format>受信箱の頁</.link>で見られます。
          </span>
        </p>

        <.form
          :let={f}
          :if={Mailer.enabled?()}
          for={@form}
          id="login_form_magic"
          action={~p"/admins/log-in"}
          phx-submit="submit_magic"
          class="form-card card"
        >
          <.input
            readonly={!!@current_scope}
            field={f[:email]}
            type="email"
            label="メールアドレス"
            autocomplete="username"
            spellcheck="false"
            required
            phx-mounted={JS.dispatch("pouch:focus")}
          />
          <.button>メールで届くリンクからログイン</.button>
        </.form>

        <.form
          :let={f}
          for={@form}
          id="login_form_password"
          action={~p"/admins/log-in"}
          phx-submit="submit_password"
          phx-trigger-action={@trigger_submit}
          class="form-card card"
        >
          <.input
            readonly={!!@current_scope}
            field={f[:email]}
            type="email"
            label="メールアドレス"
            autocomplete="username"
            spellcheck="false"
            required
          />
          <.input
            field={@form[:password]}
            type="password"
            label="パスワード"
            autocomplete="current-password"
            spellcheck="false"
          />
          <.button variant="primary" name={@form[:remember_me].name} value="true">
            ログイン（この端末に残す）
          </.button>
          <.button>今回だけログイン</.button>
        </.form>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    email =
      Phoenix.Flash.get(socket.assigns.flash, :email) ||
        get_in(socket.assigns, [:current_scope, Access.key(:admin), Access.key(:email)])

    form = to_form(%{"email" => email}, as: "admin")

    {:ok, assign(socket, page_title: "運営のログイン", form: form, trigger_submit: false)}
  end

  @impl true
  def handle_event("submit_password", _params, socket) do
    {:noreply, assign(socket, :trigger_submit, true)}
  end

  def handle_event("submit_magic", %{"admin" => %{"email" => email}}, socket) do
    if admin = Accounts.get_admin_by_email(email) do
      Accounts.deliver_login_instructions(
        admin,
        &url(~p"/admins/log-in/#{&1}")
      )
    end

    info = "登録のあるメールアドレスなら、ログイン用のリンクをお送りします。"

    {:noreply,
     socket
     |> put_flash(:info, info)
     |> push_navigate(to: ~p"/admins/log-in")}
  end

  # The mailbox page only exists where the dev routes do.
  @dev_mailbox Application.compile_env(:dialect_pouch, :dev_routes, false)
  defp dev_mailbox?, do: @dev_mailbox
end
