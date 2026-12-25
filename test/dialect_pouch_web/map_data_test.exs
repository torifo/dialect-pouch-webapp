defmodule DialectPouchWeb.MapDataTest do
  use DialectPouch.DataCase, async: true

  alias DialectPouchWeb.MapData

  test "names stay readable (4.5:1) on every tile color and step" do
    for %{path: path, region: region, name: name} <- MapData.tiles(%{}),
        count <- [1, 31, 101, 201] do
      "background:" <> rest = path |> MapData.pref_color(region) |> MapData.heat_tone(count)
      [background, "color:" <> text | _] = String.split(rest, ";")

      assert contrast(background, text) >= 4.5, "#{name} #{count}件: #{background} / #{text}"
    end
  end

  test "every prefecture has a place of its own on the board" do
    tiles = MapData.tiles(%{})
    assert length(tiles) == 47
    assert tiles |> Enum.uniq_by(&{&1.col, &1.row}) |> length() == 47
  end

  test "sorts regions north to south, unknown ones last" do
    regions =
      Enum.map(~w(jp.kansai jp.okinawa jp.aomori.tsugaru jp.hokkaido jp.kyoto), &%{path: &1})

    assert regions |> MapData.north_to_south() |> Enum.map(& &1.path) ==
             ~w(jp.hokkaido jp.aomori.tsugaru jp.kyoto jp.okinawa jp.kansai)
  end

  # WCAG 2.x relative luminance
  defp contrast(a, b) do
    [low, high] = Enum.sort([luminance(a), luminance(b)])
    (high + 0.05) / (low + 0.05)
  end

  defp luminance("#" <> hex) do
    for({<<byte::binary-size(2)>>, weight} <- Enum.zip(chunks(hex), [0.2126, 0.7152, 0.0722])) do
      c = String.to_integer(byte, 16) / 255
      weight * if(c <= 0.03928, do: c / 12.92, else: :math.pow((c + 0.055) / 1.055, 2.4))
    end
    |> Enum.sum()
  end

  defp chunks(hex), do: for(<<byte::binary-size(2) <- hex>>, do: byte)
end
