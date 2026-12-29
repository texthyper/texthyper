Rails.application.routes.draw do
  # Active Storage lets any visitor upload files. The app only stores files
  # itself, so these come before the engine's own routes and answer 404.
  not_found = ->(_env) { [ 404, {}, [] ] }
  post "rails/active_storage/direct_uploads", to: not_found
  put "rails/active_storage/disk/:encoded_token", to: not_found

  # Two hosts: the marketing page on the apex (texthyper.com) and the app on
  # app.texthyper.com (app.localhost in development). www and the old
  # texthyper.marc.io 308 to the apex with path and method intact. The
  # proxy's health check comes in by IP, so /up is left alone.
  if (canonical = ENV["HOST"].presence) && Rails.env.production?
    constraints(->(request) { !request.host.in?([ canonical, "app.#{canonical}" ]) && request.path != "/up" }) do
      match "(*path)", via: :all, to: redirect(status: 308) { |_params, request| "https://#{canonical}#{request.fullpath}" }
    end
  end

  # The JSON API (docs/openapi.yml) and the webhooks answer on either host.
  namespace :api do
    namespace :v1 do
      get "openapi.yml", to: "specs#show", as: :openapi_spec, format: false
      resource :founding_offer, only: :show
      resources :login_codes, only: :create
      resources :tokens, only: :create do
        delete :current, on: :collection, action: :destroy_current
      end
      resources :articles, only: %i[ index show create update destroy ] do
        resources :highlights, only: %i[ index create ]
        resources :reports, only: :create
      end
      namespace :highlights do
        resource :random, only: :show
      end
      resources :highlights, only: %i[ update destroy ] do
        get :card, on: :member
      end
      resources :folders, only: %i[ index create update destroy ]
      resources :tags, only: %i[ index create update destroy ]
      resource :sync, only: :show
      resource :search, only: :show
      resource :me, only: %i[ show update destroy ]
      post "me/deletion_code", to: "deletion_codes#create", as: :me_deletion_code
      resources :prompt_events, only: :create
    end
  end

  # The MCP server (docs/mcp.md): Streamable HTTP on the API's tokens or an
  # OAuth sign-in, on the app host. The same path on the apex is the page
  # about it.
  match "mcp", to: "mcp#handle", via: %i[ get post delete ], as: :mcp, format: false, constraints: { subdomain: "app" }

  # Amazon SES reports bounces and complaints here through SNS.
  namespace :webhooks do
    post "ses/notify", to: "ses#notify"
  end

  get "up" => "rails/health#show", as: :rails_health_check

  # The app.
  constraints subdomain: "app" do
    root "articles#index"

    # Accounts, without passwords: /login and /signup are the same email form,
    # /login/code takes the six-digit code from the email, /login/link is the
    # email's one-click link, /logout ends this browser's session.
    get "login", to: "sessions#new", as: :login
    post "login", to: "sessions#create"
    get "signup", to: "sessions#new", as: :signup
    delete "logout", to: "sessions#destroy", as: :logout
    resource :login_code, only: %i[ new create ], path: "login/code"
    get "login/link", to: "sessions/passwordlesses#edit", as: :login_link
    patch "login/link", to: "sessions/passwordlesses#update"

    # OAuth sign-in for MCP clients such as ChatGPT and Claude
    # (config/initializers/doorkeeper.rb): the metadata they find it by,
    # registration, the consent page and tokens.
    get ".well-known/oauth-protected-resource(/:resource)", to: "oauth/protected_resources#show", as: :oauth_protected_resource, format: false, constraints: { resource: "mcp" }
    get ".well-known/oauth-authorization-server", to: "oauth/authorization_servers#show", as: :oauth_authorization_server, format: false
    # Proves to OpenAI that the ChatGPT plugin's publisher runs this host.
    get ".well-known/openai-apps-challenge", to: "oauth/openai_challenges#show", format: false
    use_doorkeeper do
      controllers authorizations: "oauth/authorizations"
      skip_controllers :applications, :authorized_applications, :token_info
    end
    namespace :oauth do
      resources :registrations, only: :create
    end

    # The built-in sections, each a filtered article list.
    get "liked", to: "articles#index", defaults: { state: "liked" }, as: :liked
    get "archive", to: "articles#index", defaults: { state: "archived" }, as: :archive
    get "failed", to: "articles#index", defaults: { state: "failed" }, as: :failed
    get "notes", to: "notes#index"
    get "search", to: "search#index"

    resources :articles, except: %i[ new edit ] do
      scope module: :articles do
        resource :like, only: %i[ create destroy ]
        resource :archival, only: %i[ create destroy ]
        resource :progress, only: :update
        resource :move, only: :update
        resource :retry, only: :create
        resources :reports, only: :create
        resources :tags, only: %i[ create destroy ]
      end
      resources :highlights, only: %i[ index create ]
    end
    resource :bulk, only: :create, controller: "articles/bulk"
    resources :highlights, only: %i[ update destroy ] do
      resource :card, only: :show, module: :highlights
    end

    # The first-run cards on Home (User::Setup); destroying one dismisses it.
    resources :setup_steps, only: :destroy

    resources :folders, only: %i[ show create update destroy ]
    resources :tags, only: %i[ show destroy ], param: :name, constraints: { name: /.+/ }

    namespace :settings do
      root to: "accounts#show"
      resource :account, only: %i[ show update destroy ]
      resource :appearance, only: :update
      resources :api_tokens, only: %i[ create destroy ]
      resources :connected_apps, only: :destroy
      resource :library, only: :show
      resources :exports, only: %i[ create show destroy ]
      resources :imports, only: %i[ create destroy ]
    end

    resource :app_promo_dismissal, only: :create

    # The footer link and one-click header of the emails after signup.
    resource :onboarding_unsubscription, only: %i[ show create ], path: "unsubscribe"

    # The bookmarklet lands here with ?url=; the page is saved and the list shown.
    get "save", to: "saves#new"

    # A stack's "Add all" for someone who had to log in first.
    get "@:username/stacks/:stack_id/addition/new", to: "stacks/additions#new", as: :new_stack_addition

    # A short address for switchers from other apps, linked from the homepage.
    get "import", to: redirect("/settings/library#import"), as: :import
  end

  # The apex: the marketing page, the privacy policy and terms (the store
  # listings link to them), the MCP setup page, help and the API docs, and
  # a way across for any other app address (an old bookmark, a login link
  # with its host dropped). An address the app doesn't serve either gets
  # the apex's own 404. Only on the apex: the engines' routes (Active
  # Storage's proxy, which serves favicons and thumbnails) come after this
  # file, and on the app host they must get their turn rather than be sent
  # to app.app.
  app_address = ->(request) do
    next false if request.subdomain == "app"
    app_request = ActionDispatch::Request.new(Rack::MockRequest.env_for("#{request.protocol}app.#{request.host_with_port}#{request.path}", method: request.request_method))
    Rails.application.routes.router.recognize(app_request) do |route, _params|
      return true if !route.app.respond_to?(:matches?) || route.app.matches?(app_request)
    end
    false
  rescue URI::InvalidURIError # Scanners ask for paths like /blog/[slug].
    false
  end

  root "pages#home", as: :landing
  constraints(->(request) { request.subdomain != "app" }) do
    get "privacy", to: "pages#privacy"
    get "terms", to: "pages#terms"
    get "mcp", to: "pages#mcp", as: :mcp_docs
    get "help", to: "pages#help"
    # The original of the welcome article (User::StarterArticles).
    get "welcome", to: redirect("/help", status: 302)
    get "docs/api", to: "pages#api", as: :api_docs
    # The Chrome extension's options link here for Texthyper New Tab, so the
    # listing can change without a new extension release.
    get "new-tab", to: redirect { Rails.configuration.texthyper.chrome_new_tab_url.presence || "/help" }, as: :new_tab_extension
    resources :alternatives, only: %i[ index show ]
    # Where the first stack was for its first hours.
    get "@tibo_maker/shelves/founder-essays", to: redirect("/@tibo_maker/stacks/founder-essays")
    scope "@:username" do
      resources :stacks, only: :show do
        resource :addition, only: :create, module: :stacks
      end
    end
    resource :sitemap, only: :show, defaults: { format: "xml" }
    get "llms.txt", to: "pages#llms", format: false, as: :llms
    get "*path", to: redirect { |_params, request| "#{request.protocol}app.#{request.host_with_port}#{request.fullpath}" }, constraints: app_address
    match "*path", to: "pages#not_found", via: :all, format: false
  end
end
