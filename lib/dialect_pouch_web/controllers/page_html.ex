defmodule DialectPouchWeb.PageHTML do
  @moduledoc """
  This module contains pages rendered by PageController.

  See the `page_html` directory for all templates available.
  """
  use DialectPouchWeb, :html

  embed_templates "page_html/*"

  # 見本の 1 場面：スマホの画面の絵と、その下の一言・本物で試すボタン
  attr :id, :string, default: nil, doc: "id of the link to the real thing"
  attr :on, :boolean, default: false
  attr :label, :string, required: true, doc: "what the picture shows, in words"
  attr :title, :string, required: true
  attr :path, :string, required: true
  attr :action, :string, required: true
  slot :text, required: true
  slot :inner_block, required: true

  defp howto_scene(assigns) do
    ~H"""
    <article class="howto__scene" data-on={@on}>
      <div class="howto__screen" role="img" aria-label={@label}>
        <div class="howto__phone" inert>
          <p class="howto__bar"><Layouts.brand_mark />方言ポーチ<span>見本</span></p>
          <div class="howto__app">{render_slot(@inner_block)}</div>
        </div>
      </div>
      <div class="howto__say">
        <h3 class="howto__title">
          <span :for={part <- String.split(@title, ~r/(?<=、)/u)} class="nb">{part}</span>
        </h3>
        <p class="help">{render_slot(@text)}</p>
        <.link id={@id} navigate={@path} class="btn btn--primary">{@action}</.link>
      </div>
    </article>
    """
  end

  # 1 文字ずつ打たれる文
  attr :text, :string, required: true

  defp typed(assigns) do
    # 字の間に空白を入れないので、整形させない
    ~H|<span
  :for={{char, i} <- Enum.with_index(String.graphemes(@text))}
  class="howto__char"
  style={"--i:#{i}"}
  phx-no-format
>{char}</span>|
  end

  # 9754 → 「9,754」
  defp with_commas(number),
    do: number |> to_string() |> String.replace(~r/\d(?=(\d{3})+$)/, "\\0,")
end
