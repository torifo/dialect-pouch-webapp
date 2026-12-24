defmodule DialectPouch.ReleaseTest do
  use DialectPouchWeb.ConnCase, async: true

  import ExUnit.CaptureIO

  alias DialectPouch.{Accounts, Release}

  test "admin_login_link/1 adds a curator once and prints a link that logs in", %{conn: conn} do
    output = capture_io(fn -> Release.admin_login_link("curator@example.com") end)
    assert output =~ "新しい運営のアカウントを作りました"

    output = capture_io(fn -> Release.admin_login_link("curator@example.com") end)
    refute output =~ "新しい運営のアカウントを作りました"

    [_, path, token] = Regex.run(~r{^http://[^/]+(/admins/log-in/(\S+))$}m, output)
    assert conn |> get(path) |> html_response(200) =~ "curator@example.com"
    assert {:ok, {%{email: "curator@example.com"}, _}} = Accounts.login_admin_by_magic_link(token)
  end
end
