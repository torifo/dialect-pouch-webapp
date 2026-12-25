defmodule DialectPouchWeb.PageHTML do
  @moduledoc """
  This module contains pages rendered by PageController.

  See the `page_html` directory for all templates available.
  """
  use DialectPouchWeb, :html

  embed_templates "page_html/*"

  # 9754 → 「9,754」
  defp with_commas(number),
    do: number |> to_string() |> String.replace(~r/\d(?=(\d{3})+$)/, "\\0,")
end
