defmodule DialectPouchWeb.AdminLive.SettingsTest do
  use DialectPouchWeb.ConnCase, async: true

  alias DialectPouch.Accounts
  import Phoenix.LiveViewTest
  import DialectPouch.AccountsFixtures

  describe "Settings page" do
    test "renders settings page", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> log_in_admin(admin_fixture())
        |> live(~p"/admins/settings")

      assert html =~ "メールアドレスを変える"
      assert html =~ "パスワードを保存"
    end

    test "redirects if admin is not logged in", %{conn: conn} do
      assert {:error, redirect} = live(conn, ~p"/admins/settings")

      assert {:redirect, %{to: path, flash: flash}} = redirect
      assert path == ~p"/admins/log-in"
      assert %{"error" => "この頁を開くには、ログインしてください。"} = flash
    end

    test "redirects if admin is not in sudo mode", %{conn: conn} do
      {:ok, conn} =
        conn
        |> log_in_admin(admin_fixture(),
          token_authenticated_at: DateTime.add(DateTime.utc_now(:second), -11, :minute)
        )
        |> live(~p"/admins/settings")
        |> follow_redirect(conn, ~p"/admins/log-in")

      assert conn.resp_body =~ "この頁を開くには、もう一度ログインしてください。"
    end
  end

  describe "update email form" do
    setup %{conn: conn} do
      admin = admin_fixture()
      %{conn: log_in_admin(conn, admin), admin: admin}
    end

    test "updates the admin email", %{conn: conn, admin: admin} do
      new_email = unique_admin_email()

      {:ok, lv, _html} = live(conn, ~p"/admins/settings")

      result =
        lv
        |> form("#email_form", %{
          "admin" => %{"email" => new_email}
        })
        |> render_submit()

      assert result =~ "確認のリンクを送りました"
      assert Accounts.get_admin_by_email(admin.email)
    end

    test "renders errors with invalid data (phx-change)", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admins/settings")

      result =
        lv
        |> element("#email_form")
        |> render_change(%{
          "action" => "update_email",
          "admin" => %{"email" => "with spaces"}
        })

      assert result =~ "メールアドレスを変える"
      assert result =~ "@ を入れ、空白を入れずに書いてください"
    end

    test "renders errors with invalid data (phx-submit)", %{conn: conn, admin: admin} do
      {:ok, lv, _html} = live(conn, ~p"/admins/settings")

      result =
        lv
        |> form("#email_form", %{
          "admin" => %{"email" => admin.email}
        })
        |> render_submit()

      assert result =~ "メールアドレスを変える"
      assert result =~ "いまと同じです"
    end
  end

  describe "update password form" do
    setup %{conn: conn} do
      admin = admin_fixture()
      %{conn: log_in_admin(conn, admin), admin: admin}
    end

    test "updates the admin password", %{conn: conn, admin: admin} do
      new_password = valid_admin_password()

      {:ok, lv, _html} = live(conn, ~p"/admins/settings")

      form =
        form(lv, "#password_form", %{
          "admin" => %{
            "email" => admin.email,
            "password" => new_password,
            "password_confirmation" => new_password
          }
        })

      render_submit(form)

      new_password_conn = follow_trigger_action(form, conn)

      assert redirected_to(new_password_conn) == ~p"/admins/settings"

      assert get_session(new_password_conn, :admin_token) != get_session(conn, :admin_token)

      assert Phoenix.Flash.get(new_password_conn.assigns.flash, :info) =~
               "パスワードを変えました"

      assert Accounts.get_admin_by_email_and_password(admin.email, new_password)
    end

    test "renders errors with invalid data (phx-change)", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admins/settings")

      result =
        lv
        |> element("#password_form")
        |> render_change(%{
          "admin" => %{
            "password" => "too short",
            "password_confirmation" => "does not match"
          }
        })

      assert result =~ "パスワードを保存"
      assert result =~ "12 文字以上にしてください"
      assert result =~ "上のパスワードと違います"
    end

    test "renders errors with invalid data (phx-submit)", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/admins/settings")

      result =
        lv
        |> form("#password_form", %{
          "admin" => %{
            "password" => "too short",
            "password_confirmation" => "does not match"
          }
        })
        |> render_submit()

      assert result =~ "パスワードを保存"
      assert result =~ "12 文字以上にしてください"
      assert result =~ "上のパスワードと違います"
    end
  end

  describe "confirm email" do
    setup %{conn: conn} do
      admin = admin_fixture()
      email = unique_admin_email()

      token =
        extract_admin_token(fn url ->
          Accounts.deliver_admin_update_email_instructions(
            %{admin | email: email},
            admin.email,
            url
          )
        end)

      %{conn: log_in_admin(conn, admin), token: token, email: email, admin: admin}
    end

    test "updates the admin email once", %{conn: conn, admin: admin, token: token, email: email} do
      {:error, redirect} = live(conn, ~p"/admins/settings/confirm-email/#{token}")

      assert {:live_redirect, %{to: path, flash: flash}} = redirect
      assert path == ~p"/admins/settings"
      assert %{"info" => message} = flash
      assert message == "メールアドレスを変えました。"
      refute Accounts.get_admin_by_email(admin.email)
      assert Accounts.get_admin_by_email(email)

      # use confirm token again
      {:error, redirect} = live(conn, ~p"/admins/settings/confirm-email/#{token}")
      assert {:live_redirect, %{to: path, flash: flash}} = redirect
      assert path == ~p"/admins/settings"
      assert %{"error" => message} = flash
      assert message == "メールアドレスを変えるリンクが正しくないか、期限が切れています。"
    end

    test "does not update email with invalid token", %{conn: conn, admin: admin} do
      {:error, redirect} = live(conn, ~p"/admins/settings/confirm-email/oops")
      assert {:live_redirect, %{to: path, flash: flash}} = redirect
      assert path == ~p"/admins/settings"
      assert %{"error" => message} = flash
      assert message == "メールアドレスを変えるリンクが正しくないか、期限が切れています。"
      assert Accounts.get_admin_by_email(admin.email)
    end

    test "redirects if admin is not logged in", %{token: token} do
      conn = build_conn()
      {:error, redirect} = live(conn, ~p"/admins/settings/confirm-email/#{token}")
      assert {:redirect, %{to: path, flash: flash}} = redirect
      assert path == ~p"/admins/log-in"
      assert %{"error" => message} = flash
      assert message == "この頁を開くには、ログインしてください。"
    end
  end
end
