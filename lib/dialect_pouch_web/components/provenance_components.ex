defmodule DialectPouchWeb.ProvenanceComponents do
  @moduledoc """
  Components for displaying entry provenance / source attribution.
  """
  use Phoenix.Component

  import DialectPouchWeb.CoreComponents

  @doc """
  Renders a provenance badge.

  Shows "確定" for verified entries; otherwise shows source platform,
  optional link, license, and observed author.

  ## Examples

      <.provenance_badge provenance={@entry.provenance} />

  """
  attr :provenance, :any, required: true, doc: "a %Provenance{} struct or nil"

  def provenance_badge(%{provenance: nil} = assigns) do
    ~H"""
    <div class="prov-card">
      <span class="badge badge--source">出典情報なし</span>
    </div>
    """
  end

  def provenance_badge(assigns) do
    ~H"""
    <div class="prov-card" data-reliability={to_string(@provenance.reliability)}>
      <.reliability_badge provenance={@provenance} />
      <dl class="prov-dl">
        <div>
          <dt>出典</dt>
          <dd><.source_link provenance={@provenance} /></dd>
        </div>
        <div :if={@provenance.source_license && @provenance.source_license != ""}>
          <dt>ライセンス</dt>
          <dd>{@provenance.source_license}</dd>
        </div>
        <div :if={@provenance.observed_author && @provenance.observed_author != ""}>
          <dt>投稿者</dt>
          <dd>{@provenance.observed_author}</dd>
        </div>
        <div>
          <dt>確認の状況</dt>
          <dd>
            {if @provenance.reliability == :verified,
              do: "出典を確認済み",
              else: "まだ確かめていません"}
          </dd>
        </div>
      </dl>
    </div>
    """
  end

  @doc """
  Renders the source platform as a link (if `source_url` present) or plain text.
  """
  attr :provenance, :any, required: true

  def source_link(%{provenance: %{source_url: url}} = assigns) when url not in [nil, ""] do
    ~H"""
    <a href={@provenance.source_url} target="_blank" rel="noopener noreferrer" class="ext">
      {source_name(@provenance)} <.icon name="hero-arrow-top-right-on-square" class="size-4" />
    </a>
    """
  end

  def source_link(assigns), do: ~H"<span>{source_name(@provenance)}</span>"

  @doc "Where an entry comes from, in words visitors know."
  def source_name(%{kind: :user}), do: "ユーザー投稿"
  def source_name(%{source_platform: "wik" <> _ = name}), do: String.capitalize(name)
  def source_name(%{source_platform: name}) when name not in [nil, ""], do: name
  def source_name(%{source_url: url}) when url not in [nil, ""], do: url
  def source_name(_provenance), do: "不明"
end
