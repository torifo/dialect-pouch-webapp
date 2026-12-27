defmodule DialectPouch.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      DialectPouchWeb.Telemetry,
      DialectPouch.Repo,
      {DNSCluster, query: Application.get_env(:dialect_pouch, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: DialectPouch.PubSub},
      {DialectPouch.RateLimiter, [clean_period: :timer.minutes(10)]},
      DialectPouchWeb.Endpoint
    ]

    opts = [strategy: :one_for_one, name: DialectPouch.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @impl true
  def config_change(changed, _new, removed) do
    DialectPouchWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
