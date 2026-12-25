defmodule DialectPouch.Repo.Migrations.AddInSentencesToSenses do
  use Ecto.Migration

  # Whether the word can stand in for its standard word inside a sentence.
  # See DialectPouch.Conversion.convert_sentence_by_region/1.
  def change do
    alter table(:senses) do
      add :in_sentences, :boolean, null: false, default: true
    end
  end
end
