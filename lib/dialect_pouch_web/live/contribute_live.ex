defmodule DialectPouchWeb.ContributeLive do
  use DialectPouchWeb, :live_view

  alias DialectPouchWeb.{ClientIP, ContributeForm}

  # The map links here with `?region=`, to have it chosen already.
  @impl true
  def mount(params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "方言を教える")
     |> assign(:rate_key, ClientIP.from_socket(socket))
     |> assign(:prefill, prefill(params))}
  end

  defp prefill(params) do
    for {key, name} <- [{"region", "region_path"}, {"meaning", "meaning"}],
        value = params[key],
        is_binary(value) and String.length(value) <= 200,
        into: %{},
        do: {name, value}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      current_scope={@current_scope}
      active_tab={:contribute}
      back={~p"/"}
    >
      <div id="contribute-page" class="wrap wrap-narrow page">
        <h1 class="page-title">方言を教える</h1>
        <p class="help">地元のことば、家族のことばを、1 つから教えてください。</p>

        <div class="form-card card">
          <.live_component
            module={ContributeForm}
            id="contribute"
            rate_key={@rate_key}
            prefill={@prefill}
          />
        </div>
      </div>
    </Layouts.app>
    """
  end
end
