# Seeds dialect-pouch from priv/seed_data/.
#
#     mix run priv/repo/seeds.exs
#
# Loads the region tree (regions_seed.json) then the cited default dialect
# entries (dialect/*.json). Safe to run again: regions are skipped if their path
# exists, entries if their slug does. Only `in_sentences` is brought up to date.

require Logger

alias DialectPouch.{Conversion, Dictionary, Regions, Repo}

seed_dir = Path.join(:code.priv_dir(:dialect_pouch), "seed_data")

read_json = fn path -> path |> File.read!() |> Jason.decode!() end

# --- Regions (parents first, idempotent by path) ---
region_file = Path.join(seed_dir, "regions_seed.json")
regions = read_json.(region_file)["regions"]

regions
|> Enum.sort_by(fn r -> r["path"] |> String.split(".") |> length() end)
|> Enum.each(fn r ->
  case Regions.get_region_by_path(r["path"]) do
    nil ->
      parent = r["parent_path"] && Regions.get_region_by_path(r["parent_path"])

      {:ok, _} =
        Regions.create_region(%{
          name: r["name"],
          level: String.to_existing_atom(r["level"]),
          path: r["path"],
          parent_id: parent && parent.id
        })

    _ ->
      :ok
  end
end)

Logger.info("Regions seeded: #{length(regions)} declared")

# --- Dialect entries (idempotent by generated slug) ---
%{inserted: inserted, skipped: skipped} =
  seed_dir
  |> Path.join("dialect")
  |> Path.join("*.json")
  |> Path.wildcard()
  |> Enum.reduce(%{inserted: 0, skipped: 0}, fn file, acc ->
    data = read_json.(file)
    region = Regions.get_region_by_path(data["region_path"])

    unless region do
      Logger.warning("No region for #{data["region_path"]} (#{file}) — skipping file.")
    end

    src = data["source"] || %{}
    label = data["region_path"] |> String.split(".") |> List.last()

    if region do
      Enum.reduce(data["entries"], acc, fn e, totals ->
        slug = Dictionary.slug("#{e["headword"]}-#{label}")

        in_sentences = Map.get(e, "in_sentences", true)

        if entry = Dictionary.get_by_slug_admin(slug) do
          for %{gloss: gloss} = sense <- entry.senses, gloss == e["meaning"] do
            sense |> Ecto.Changeset.change(in_sentences: in_sentences) |> Repo.update!()
          end

          %{totals | skipped: totals.skipped + 1}
        else
          attrs = %{
            headword: e["headword"],
            reading: e["reading"],
            status: :published,
            slug: slug,
            senses: [
              %{
                gloss: e["meaning"],
                standard_lemma: Conversion.primary_lemma(e["meaning"]),
                in_sentences: in_sentences
              }
            ],
            examples:
              case e["example"] do
                ex when is_binary(ex) and ex != "" -> [%{text: ex}]
                _ -> []
              end,
            provenance: %{
              kind: :community,
              reliability: :unverified,
              source_platform: src["platform"],
              source_url: src["url"],
              source_license: src["license"],
              observed_at: src["observed_at"]
            }
          }

          case Dictionary.create_entry(attrs, [region.id]) do
            {:ok, _} ->
              %{totals | inserted: totals.inserted + 1}

            {:error, reason} ->
              Logger.warning(
                "Failed entry #{e["headword"]} (#{data["region_path"]}): #{inspect(reason)}"
              )

              totals
          end
        end
      end)
    else
      acc
    end
  end)

Logger.info("Dialect entries seeded: #{inserted} inserted, #{skipped} skipped.")
