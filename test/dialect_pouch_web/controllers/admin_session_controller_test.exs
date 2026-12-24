defmodule DialectPouchWeb.AdminSessionControllerTest do
  use DialectPouchWeb.ConnCase, async: true

  import DialectPouch.AccountsFixtures
  alias DialectPouch.Accounts

  setup do
    %{unconfirmed_admin: unconfirmed_admin_fixture(), admin: admin_fixture()}
  end

  describe "POST /admins/log-in - email and password" do
    test "passwords cannot be guessed by trying on and on", %{conn: conn, admin: admin} do
      attempt = %{"admin" => %{"email" => admin.email, "password" => "wrong password"}}

      flash = fn conn ->
        Phoenix.Flash.get(post(conn, ~p"/admins/log-in", attempt).assigns.flash, :error)
      end

      for _ <- 1..10, do: assert(flash.(conn) =~ "パスワードが違います")
      assert flash.(conn) =~ "1 分ほど待ってから"
    end

    test "logs the admin in", %{conn: conn, admin: admin} do
      admin = set_password(admin)

      conn =
        post(conn, ~p"/admins/log-in", %{
          "admin" => %{"email" => admin.email, "password" => valid_admin_password()}
        })

      assert get_session(conn, :admin_token)
      assert redirected_to(conn) == ~p"/admin/moderation"

      # Now do a logged in request and assert on the menu
      conn = get(conn, ~p"/")
      response = html_response(conn, 200)
      assert response =~ admin.email
      assert response =~ ~p"/admins/settings"
      assert response =~ ~p"/admins/log-out"
    end

    test "logs the admin in with remember me", %{conn: conn, admin: admin} do
      admin = set_password(admin)

      conn =
        post(conn, ~p"/admins/log-in", %{
          "admin" => %{
            "email" => admin.email,
            "password" => valid_admin_password(),
            "remember_me" => "true"
          }
        })

      assert conn.resp_cookies["_dialect_pouch_web_admin_remember_me"]
      assert redirected_to(conn) == ~p"/admin/moderation"
    end

    test "logs the admin in with return to", %{conn: conn, admin: admin} do
      admin = set_password(admin)

      conn =
        conn
        |> init_test_session(admin_return_to: "/foo/bar")
        |> post(~p"/admins/log-in", %{
          "admin" => %{
            "email" => admin.email,
            "password" => valid_admin_password()
          }
        })

      assert redirected_to(conn) == "/foo/bar"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "ログインしました"
    end

    test "redirects to login page with invalid credentials", %{conn: conn, admin: admin} do
      conn =
        post(conn, ~p"/admins/log-in?mode=password", %{
          "admin" => %{"email" => admin.email, "password" => "invalid_password"}
        })

      assert Phoenix.Flash.get(conn.assigns.flash, :error) == "メールアドレスかパスワードが違います。"
      assert redirected_to(conn) == ~p"/admins/log-in"
    end
  end

  describe "POST /admins/log-in - magic link" do
    test "logs the admin in", %{conn: conn, admin: admin} do
      {token, _hashed_token} = generate_admin_magic_link_token(admin)

      conn =
        post(conn, ~p"/admins/log-in", %{
          "admin" => %{"token" => token}
        })

      assert get_session(conn, :admin_token)
      assert redirected_to(conn) == ~p"/admin/moderation"

      # Now do a logged in request and assert on the menu
      conn = get(conn, ~p"/")
      response = html_response(conn, 200)
      assert response =~ admin.email
      assert response =~ ~p"/admins/settings"
      assert response =~ ~p"/admins/log-out"
    end

    test "confirms unconfirmed admin", %{conn: conn, unconfirmed_admin: admin} do
      {token, _hashed_token} = generate_admin_magic_link_token(admin)
      refute admin.confirmed_at

      conn =
        post(conn, ~p"/admins/log-in", %{
          "admin" => %{"token" => token},
          "_action" => "confirmed"
        })

      assert get_session(conn, :admin_token)
      assert redirected_to(conn) == ~p"/admin/moderation"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "登録が終わりました"

      assert Accounts.get_admin!(admin.id).confirmed_at

      # Now do a logged in request and assert on the menu
      conn = get(conn, ~p"/")
      response = html_response(conn, 200)
      assert response =~ admin.email
      assert response =~ ~p"/admins/settings"
      assert response =~ ~p"/admins/log-out"
    end

    test "redirects to login page when magic link is invalid", %{conn: conn} do
      conn =
        post(conn, ~p"/admins/log-in", %{
          "admin" => %{"token" => "invalid"}
        })

      assert Phoenix.Flash.get(conn.assigns.flash, :error) ==
               "ログイン用のリンクが正しくないか、期限が切れています。"

      assert redirected_to(conn) == ~p"/admins/log-in"
    end
  end

  describe "DELETE /admins/log-out" do
    test "logs the admin out", %{conn: conn, admin: admin} do
      conn = conn |> log_in_admin(admin) |> delete(~p"/admins/log-out")
      assert redirected_to(conn) == ~p"/"
      refute get_session(conn, :admin_token)
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "ログアウトしました"
    end

    test "succeeds even if the admin is not logged in", %{conn: conn} do
      conn = delete(conn, ~p"/admins/log-out")
      assert redirected_to(conn) == ~p"/"
      refute get_session(conn, :admin_token)
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "ログアウトしました"
    end
  end
end
