defmodule DialectPouchWeb.AdminSessionController do
  use DialectPouchWeb, :controller

  alias DialectPouch.{Accounts, RateLimiter}
  alias DialectPouchWeb.{AdminAuth, ClientIP}

  plug :limit_attempts when action == :create

  def create(conn, %{"_action" => "confirmed"} = params) do
    create(conn, params, "登録が終わりました。")
  end

  def create(conn, params) do
    create(conn, params, "ログインしました。")
  end

  # magic link login
  defp create(conn, %{"admin" => %{"token" => token} = admin_params}, info) do
    case Accounts.login_admin_by_magic_link(token) do
      {:ok, {admin, tokens_to_disconnect}} ->
        AdminAuth.disconnect_sessions(tokens_to_disconnect)

        conn
        |> put_flash(:info, info)
        |> AdminAuth.log_in_admin(admin, admin_params)

      _ ->
        conn
        |> put_flash(:error, "ログイン用のリンクが正しくないか、期限が切れています。")
        |> redirect(to: ~p"/admins/log-in")
    end
  end

  # email + password login
  defp create(conn, %{"admin" => admin_params}, info) do
    %{"email" => email, "password" => password} = admin_params

    if admin = Accounts.get_admin_by_email_and_password(email, password) do
      conn
      |> put_flash(:info, info)
      |> AdminAuth.log_in_admin(admin, admin_params)
    else
      # In order to prevent user enumeration attacks, don't disclose whether the email is registered.
      conn
      |> put_flash(:error, "メールアドレスかパスワードが違います。")
      |> put_flash(:email, String.slice(email, 0, 160))
      |> redirect(to: ~p"/admins/log-in")
    end
  end

  def update_password(conn, %{"admin" => admin_params} = params) do
    admin = conn.assigns.current_scope.admin
    true = Accounts.sudo_mode?(admin)
    {:ok, {_admin, expired_tokens}} = Accounts.update_admin_password(admin, admin_params)

    # disconnect all existing LiveViews with old sessions
    AdminAuth.disconnect_sessions(expired_tokens)

    conn
    |> put_session(:admin_return_to, ~p"/admins/settings")
    |> create(params, "パスワードを変えました。")
  end

  # Keeps passwords from being guessed by trying.
  defp limit_attempts(conn, _opts) do
    case RateLimiter.hit("login:" <> ClientIP.from_conn(conn), 60_000, 10) do
      {:allow, _count} ->
        conn

      {:deny, _retry_ms} ->
        conn
        |> put_flash(:error, "続けて試せる回数を超えました。1 分ほど待ってからお試しください。")
        |> redirect(to: ~p"/admins/log-in")
        |> halt()
    end
  end

  def delete(conn, _params) do
    conn
    |> put_flash(:info, "ログアウトしました。")
    |> AdminAuth.log_out_admin()
  end
end
