defmodule DialectPouchWeb.Router do
  use DialectPouchWeb, :router

  import DialectPouchWeb.AdminAuth

  # Scripts run only from this site's files, so a tag that slips into posted text
  # does nothing. Inline styles stay allowed: the map colors its tiles with them.
  @csp Enum.join(
         [
           "default-src 'self'",
           "style-src 'self' 'unsafe-inline' https://fonts.googleapis.com",
           "font-src 'self' https://fonts.gstatic.com",
           "img-src 'self' data:",
           "object-src 'none'",
           "base-uri 'self'",
           "form-action 'self'",
           "frame-ancestors 'self'"
         ],
         "; "
       )

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {DialectPouchWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers, %{"content-security-policy" => @csp}
    plug :fetch_current_scope_for_admin
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", DialectPouchWeb do
    pipe_through :browser

    get "/", PageController, :home
    get "/sitemap.xml", SitemapController, :index

    live_session :public,
      on_mount: [{DialectPouchWeb.AdminAuth, :mount_current_scope}] do
      live "/search", SearchLive, :index
      live "/e/:slug", EntryLive, :show
      live "/convert", ConvertLive, :index
      live "/regions", RegionIndexLive, :index
      live "/r/:region_path", RegionLive, :show
      live "/contribute", ContributeLive, :index
    end
  end

  # Other scopes may use custom stacks.
  # scope "/api", DialectPouchWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:dialect_pouch, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    # These two pages bring their own inline scripts.
    pipeline :dev_tools do
      plug :delete_resp_header, "content-security-policy"
    end

    scope "/dev" do
      pipe_through [:browser, :dev_tools]

      live_dashboard "/dashboard", metrics: DialectPouchWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", DialectPouchWeb do
    pipe_through [:browser, :require_authenticated_admin]

    live_session :require_authenticated_admin,
      on_mount: [{DialectPouchWeb.AdminAuth, :require_authenticated}] do
      live "/admins/settings", AdminLive.Settings, :edit
      live "/admins/settings/confirm-email/:token", AdminLive.Settings, :confirm_email
      live "/admin/moderation", AdminLive.Moderation, :index
    end

    post "/admins/update-password", AdminSessionController, :update_password
  end

  scope "/", DialectPouchWeb do
    pipe_through [:browser]

    live_session :current_admin,
      on_mount: [{DialectPouchWeb.AdminAuth, :mount_current_scope}] do
      live "/admins/log-in", AdminLive.Login, :new
      live "/admins/log-in/:token", AdminLive.Confirmation, :new
    end

    post "/admins/log-in", AdminSessionController, :create
    delete "/admins/log-out", AdminSessionController, :delete
  end
end
