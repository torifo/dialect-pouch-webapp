defmodule DialectPouchWeb.AdminLive.Settings do
  use DialectPouchWeb, :live_view

  on_mount {DialectPouchWeb.AdminAuth, :require_sudo_mode}

  alias DialectPouch.{Accounts, Mailer}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="wrap wrap-narrow page">
        <.header>
          アカウントの設定
          <:subtitle>{@current_email}</:subtitle>
        </.header>

        <.form
          :if={Mailer.enabled?()}
          for={@email_form}
          id="email_form"
          phx-submit="update_email"
          phx-change="validate_email"
          class="form-card card"
        >
          <.input
            field={@email_form[:email]}
            type="email"
            label="メールアドレス"
            autocomplete="username"
            spellcheck="false"
            required
          />
          <.button phx-disable-with="変えています…">メールアドレスを変える</.button>
        </.form>

        <.form
          for={@password_form}
          id="password_form"
          action={~p"/admins/update-password"}
          method="post"
          phx-change="validate_password"
          phx-submit="update_password"
          phx-trigger-action={@trigger_submit}
          class="form-card card"
        >
          <input
            name={@password_form[:email].name}
            type="hidden"
            id="hidden_admin_email"
            spellcheck="false"
            value={@current_email}
          />
          <.input
            field={@password_form[:password]}
            type="password"
            label="新しいパスワード"
            autocomplete="new-password"
            spellcheck="false"
            required
          />
          <.input
            field={@password_form[:password_confirmation]}
            type="password"
            label="新しいパスワード（もう一度）"
            autocomplete="new-password"
            spellcheck="false"
          />
          <.button phx-disable-with="保存しています…">パスワードを保存</.button>
        </.form>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"token" => token}, _session, socket) do
    socket =
      case Accounts.update_admin_email(socket.assigns.current_scope.admin, token) do
        {:ok, _admin} ->
          put_flash(socket, :info, "メールアドレスを変えました。")

        {:error, _} ->
          put_flash(socket, :error, "メールアドレスを変えるリンクが正しくないか、期限が切れています。")
      end

    {:ok, push_navigate(socket, to: ~p"/admins/settings")}
  end

  def mount(_params, _session, socket) do
    admin = socket.assigns.current_scope.admin
    email_changeset = Accounts.change_admin_email(admin, %{}, validate_unique: false)
    password_changeset = Accounts.change_admin_password(admin, %{}, hash_password: false)

    socket =
      socket
      |> assign(:page_title, "アカウントの設定")
      |> assign(:current_email, admin.email)
      |> assign(:email_form, to_form(email_changeset))
      |> assign(:password_form, to_form(password_changeset))
      |> assign(:trigger_submit, false)

    {:ok, socket}
  end

  @impl true
  def handle_event("validate_email", params, socket) do
    %{"admin" => admin_params} = params

    email_form =
      socket.assigns.current_scope.admin
      |> Accounts.change_admin_email(admin_params, validate_unique: false)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, email_form: email_form)}
  end

  def handle_event("update_email", params, socket) do
    %{"admin" => admin_params} = params
    admin = socket.assigns.current_scope.admin
    true = Accounts.sudo_mode?(admin)

    case Accounts.change_admin_email(admin, admin_params) do
      %{valid?: true} = changeset ->
        Accounts.deliver_admin_update_email_instructions(
          Ecto.Changeset.apply_action!(changeset, :insert),
          admin.email,
          &url(~p"/admins/settings/confirm-email/#{&1}")
        )

        info = "新しいメールアドレスに、確認のリンクを送りました。"
        {:noreply, socket |> put_flash(:info, info)}

      changeset ->
        {:noreply, assign(socket, :email_form, to_form(changeset, action: :insert))}
    end
  end

  def handle_event("validate_password", params, socket) do
    %{"admin" => admin_params} = params

    password_form =
      socket.assigns.current_scope.admin
      |> Accounts.change_admin_password(admin_params, hash_password: false)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, password_form: password_form)}
  end

  def handle_event("update_password", params, socket) do
    %{"admin" => admin_params} = params
    admin = socket.assigns.current_scope.admin
    true = Accounts.sudo_mode?(admin)

    case Accounts.change_admin_password(admin, admin_params) do
      %{valid?: true} = changeset ->
        {:noreply, assign(socket, trigger_submit: true, password_form: to_form(changeset))}

      changeset ->
        {:noreply, assign(socket, password_form: to_form(changeset, action: :insert))}
    end
  end
end
