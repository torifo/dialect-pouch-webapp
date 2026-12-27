defmodule DialectPouch.Release do
  @moduledoc """
  Used for executing DB release tasks when run in production without Mix
  installed.
  """
  use DialectPouchWeb, :verified_routes

  alias DialectPouch.Accounts

  @app :dialect_pouch

  def migrate do
    load_app()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end
  end

  def rollback(repo, version) do
    load_app()
    {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :down, to: version))
  end

  @doc """
  Seed the database from priv/repo/seeds.exs (regions + cited default dialect
  entries). For existing entries, only `in_sentences` is synchronized.

  Run in production:
      bin/dialect_pouch eval "DialectPouch.Release.seed()"
  """
  def seed do
    load_app()
    seeds = Path.join([:code.priv_dir(@app), "repo", "seeds.exs"])

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, fn _repo -> Code.eval_file(seeds) end)
    end
  end

  @doc """
  Prints a one-time login link for a curator, valid for 15 minutes. An unknown
  email becomes a new curator: this is the only way to add one, there is no
  public sign-up. Needs the running app, hence `rpc`:

      bin/dialect_pouch rpc 'DialectPouch.Release.admin_login_link("you@example.com")'
  """
  def admin_login_link(email) do
    admin =
      with nil <- Accounts.get_admin_by_email(email) do
        {:ok, admin} = Accounts.register_admin(%{email: email})
        IO.puts("新しい運営のアカウントを作りました: #{admin.email}")
        admin
      end

    IO.puts(url(~p"/admins/log-in/#{Accounts.create_login_token(admin)}"))
  end

  defp repos do
    Application.fetch_env!(@app, :ecto_repos)
  end

  defp load_app do
    # Many platforms require SSL when connecting to the database
    Application.ensure_all_started(:ssl)
    Application.ensure_loaded(@app)
  end
end
