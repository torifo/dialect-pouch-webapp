defmodule DialectPouch.Repo.Migrations.AddReporters do
  use Ecto.Migration

  # Who reported a post, instead of how often it was reported. See DialectPouch.Reports.
  def change do
    alter table(:entries) do
      add :reporters, {:array, :string}, null: false, default: []
    end

    alter table(:entry_remarks) do
      add :reporters, {:array, :string}, null: false, default: []
      remove :report_count, :integer, null: false, default: 0
    end
  end
end
