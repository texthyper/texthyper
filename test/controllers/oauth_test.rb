require "test_helper"

# OAuth sign-in for the MCP server, the way ChatGPT and Claude do it: find
# the metadata from /mcp's 401, register, send the user to log in and
# consent, trade the code (with its PKCE verifier) for tokens, call /mcp.
class OauthTest < ActionDispatch::IntegrationTest
  CLAUDE_CALLBACK = "https://claude.ai/api/mcp/auth_callback"

  setup do
    @user = users(:marc)
    @verifier = SecureRandom.urlsafe_base64(48)
  end

  test "/mcp's 401 points at the metadata, which leads to the authorization server" do
    post mcp_path, params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :unauthorized
    assert_equal %(Bearer realm="Texthyper", resource_metadata="http://app.localhost/.well-known/oauth-protected-resource/mcp"), response.headers["WWW-Authenticate"]

    get "/.well-known/oauth-protected-resource/mcp"
    assert_response :success
    assert_equal "http://app.localhost/mcp", response.parsed_body["resource"]
    assert_equal [ "http://app.localhost" ], response.parsed_body["authorization_servers"]
    assert_equal [ "mcp" ], response.parsed_body["scopes_supported"]

    get "/.well-known/oauth-protected-resource"
    assert_equal "http://app.localhost/mcp", response.parsed_body["resource"]

    get "/.well-known/oauth-authorization-server"
    metadata = response.parsed_body
    assert_equal "http://app.localhost", metadata["issuer"]
    assert_equal "http://app.localhost/oauth/authorize", metadata["authorization_endpoint"]
    assert_equal "http://app.localhost/oauth/token", metadata["token_endpoint"]
    assert_equal "http://app.localhost/oauth/registrations", metadata["registration_endpoint"]
    assert_equal [ "S256" ], metadata["code_challenge_methods_supported"]
    assert_includes metadata["token_endpoint_auth_methods_supported"], "none"
  end

  test "registers a public client with only the mcp scope" do
    registration = register(client_name: "Claude Code", redirect_uris: [ "http://localhost:53421/callback" ], token_endpoint_auth_method: "none", scope: "mcp admin")

    assert_response :created
    assert_nil registration["client_secret"]
    assert_equal "none", registration["token_endpoint_auth_method"]
    assert_equal "mcp", registration["scope"]
    application = Doorkeeper::Application.find_by!(uid: registration["client_id"])
    assert_equal "Claude Code", application.name
    assert_not application.confidential?
  end

  test "registers a confidential client and returns its secret once" do
    registration = register(client_name: "Claude", redirect_uris: [ CLAUDE_CALLBACK ], token_endpoint_auth_method: "client_secret_post")

    assert_response :created
    assert_equal "client_secret_post", registration["token_endpoint_auth_method"]
    assert Doorkeeper::Application.by_uid_and_secret(registration["client_id"], registration["client_secret"])
    assert_not_equal registration["client_secret"], Doorkeeper::Application.find_by!(uid: registration["client_id"]).secret
  end

  test "refuses registrations it can't honour" do
    assert_equal "invalid_client_metadata", register(redirect_uris: [ CLAUDE_CALLBACK ], token_endpoint_auth_method: "private_key_jwt")["error"]
    assert_equal "invalid_redirect_uri", register(redirect_uris: [ "http://evil.example.com/callback" ])["error"]
    assert_equal "invalid_redirect_uri", register(redirect_uris: [ "javascript:alert(1)" ])["error"]
    assert_equal "invalid_redirect_uri", register(redirect_uris: [])["error"]
    assert_equal "invalid_redirect_uri", register(redirect_uris: 11.times.map { |i| "https://example.org/cb#{i}" })["error"]
    assert_response :bad_request
  end

  test "signing in: log in, consent, trade the code, call /mcp" do
    client = register(client_name: "Claude", redirect_uris: [ CLAUDE_CALLBACK ], token_endpoint_auth_method: "client_secret_post")

    get authorize_path(client)
    assert_redirected_to login_path

    post login_path, params: { email_address: @user.email_address }
    post login_code_path, params: { code: LoginCode.generate_for(@user) }
    assert_redirected_to authorize_path(client)
    follow_redirect!

    assert_response :success
    assert_select "h1", text: "Connect Claude to Texthyper?"
    assert_select "p", text: /Sends you back to claude.ai/
    assert_select "input[name=code_challenge][value=?]", challenge

    post oauth_authorization_path, params: consent_params(client)
    assert_response :redirect
    redirect = URI.parse(response.location)
    assert_equal CLAUDE_CALLBACK, "#{redirect.scheme}://#{redirect.host}#{redirect.path}"
    params = Rack::Utils.parse_query(redirect.query)
    assert_equal "xyz", params["state"]

    tokens = exchange(client, params["code"])
    assert_response :success
    assert_equal "mcp", tokens["scope"]
    assert tokens["refresh_token"].present?

    assert_equal 7, mcp_tools(tokens["access_token"]).size

    post mcp_path, params: { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: "send_feedback", arguments: { kind: "other", summary: "Hello" } } }.to_json,
      headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream", "MCP-Protocol-Version" => "2025-06-18", "Authorization" => "Bearer #{tokens["access_token"]}" }
    assert_equal "Claude", McpFeedback.sole.oauth_application.name

    post mcp_path, params: { jsonrpc: "2.0", id: 2, method: "tools/call", params: { name: "save_article", arguments: { url: "https://example.com/from-claude" } } }.to_json,
      headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream", "MCP-Protocol-Version" => "2025-06-18", "Authorization" => "Bearer #{tokens["access_token"]}" }
    article = Article.find_by!(url: "https://example.com/from-claude")
    assert_equal [ "mcp", "Claude" ], [ article.saved_via, article.saved_via_app ]
  end

  test "the code is worthless without its PKCE verifier" do
    client = register(redirect_uris: [ CLAUDE_CALLBACK ], token_endpoint_auth_method: "none")
    sign_in_as @user
    code = consent(client)

    post oauth_token_path, params: { grant_type: "authorization_code", code: code, client_id: client["client_id"], redirect_uri: CLAUDE_CALLBACK, code_verifier: "wrong" }
    assert_response :bad_request
    assert_equal "invalid_grant", response.parsed_body["error"]
  end

  test "authorization needs an S256 challenge" do
    client = register(redirect_uris: [ CLAUDE_CALLBACK ], token_endpoint_auth_method: "none")
    sign_in_as @user

    get oauth_authorization_path(client_id: client["client_id"], redirect_uri: CLAUDE_CALLBACK, response_type: "code", state: "xyz")
    assert_response :bad_request
    assert_select "h1", text: "This app can't connect"

    get oauth_authorization_path(client_id: client["client_id"], redirect_uri: CLAUDE_CALLBACK, response_type: "code", code_challenge: @verifier, code_challenge_method: "plain")
    assert_response :bad_request
    assert_select "h1", text: "This app can't connect"
  end

  test "an unregistered redirect URI gets an error page, not a redirect" do
    client = register(redirect_uris: [ CLAUDE_CALLBACK ], token_endpoint_auth_method: "none")
    sign_in_as @user

    get oauth_authorization_path(client_id: client["client_id"], redirect_uri: "https://evil.example.com/cb", response_type: "code", code_challenge: challenge, code_challenge_method: "S256")
    assert_response :bad_request
    assert_select "h1", text: "This app can't connect"
  end

  test "a loopback redirect is called an app on this computer, on any port" do
    client = register(client_name: "Claude Code", redirect_uris: [ "http://127.0.0.1/callback" ], token_endpoint_auth_method: "none")
    sign_in_as @user

    get oauth_authorization_path(client_id: client["client_id"], redirect_uri: "http://127.0.0.1:3118/callback", response_type: "code", code_challenge: challenge, code_challenge_method: "S256")
    assert_response :success
    assert_select "p", text: /an app on this computer/
  end

  test "refreshing returns a new pair, and the old refresh token dies once the new access token is used" do
    client = register(redirect_uris: [ CLAUDE_CALLBACK ], token_endpoint_auth_method: "none")
    sign_in_as @user
    tokens = exchange(client, consent(client))

    post oauth_token_path, params: { grant_type: "refresh_token", refresh_token: tokens["refresh_token"], client_id: client["client_id"] }
    assert_response :success
    refreshed = response.parsed_body
    assert_not_equal tokens["refresh_token"], refreshed["refresh_token"]

    assert_equal 7, mcp_tools(refreshed["access_token"]).size

    post oauth_token_path, params: { grant_type: "refresh_token", refresh_token: tokens["refresh_token"], client_id: client["client_id"] }
    assert_response :bad_request
    assert_equal "invalid_grant", response.parsed_body["error"]
  end

  test "expired access tokens get the 401 that makes the client refresh" do
    client = register(redirect_uris: [ CLAUDE_CALLBACK ], token_endpoint_auth_method: "none")
    sign_in_as @user
    tokens = exchange(client, consent(client))

    travel 3.hours do
      mcp_tools(tokens["access_token"])
      assert_response :unauthorized
    end
  end

  test "OAuth tokens open /mcp only, not the JSON API" do
    client = register(redirect_uris: [ CLAUDE_CALLBACK ], token_endpoint_auth_method: "none")
    sign_in_as @user
    tokens = exchange(client, consent(client))

    get api_v1_me_path, headers: { "Authorization" => "Bearer #{tokens["access_token"]}" }
    assert_response :unauthorized
  end

  test "connected apps are listed in Settings and disconnecting one cuts it off" do
    client = register(client_name: "ChatGPT", redirect_uris: [ "https://chatgpt.com/connector_platform_oauth_redirect" ], token_endpoint_auth_method: "client_secret_basic")
    sign_in_as @user
    tokens = exchange(client, consent(client, redirect_uri: "https://chatgpt.com/connector_platform_oauth_redirect"), redirect_uri: "https://chatgpt.com/connector_platform_oauth_redirect")
    application = Doorkeeper::Application.find_by!(uid: client["client_id"])

    get settings_account_path
    assert_select "#connected_apps li", text: /ChatGPT/

    delete settings_connected_app_path(application)
    assert_redirected_to settings_account_path(anchor: "connected_apps")
    assert_equal "ChatGPT disconnected.", flash[:notice]

    mcp_tools(tokens["access_token"])
    assert_response :unauthorized
    get settings_account_path
    assert_select "#connected_apps", count: 0
  end

  test "another account's app can't be disconnected" do
    client = register(redirect_uris: [ CLAUDE_CALLBACK ], token_endpoint_auth_method: "none")
    sign_in_as users(:other)
    exchange(client, consent(client))
    application = Doorkeeper::Application.find_by!(uid: client["client_id"])

    sign_in_as @user
    delete settings_connected_app_path(application)
    assert_response :not_found
    assert Doorkeeper::Application.authorized_for(users(:other)).exists?(application.id)
  end

  test "deleting the account cuts off its apps at once" do
    client = register(redirect_uris: [ CLAUDE_CALLBACK ], token_endpoint_auth_method: "none")
    sign_in_as @user
    tokens = exchange(client, consent(client))

    @user.destroy_later
    mcp_tools(tokens["access_token"])
    assert_response :unauthorized
  end

  private
    def register(metadata)
      post oauth_registrations_path, params: metadata.to_json, headers: { "Content-Type" => "application/json" }
      response.parsed_body
    end

    def challenge
      Base64.urlsafe_encode64(Digest::SHA256.digest(@verifier), padding: false)
    end

    def consent_params(client, redirect_uri: CLAUDE_CALLBACK)
      { client_id: client["client_id"], redirect_uri: redirect_uri, response_type: "code", state: "xyz", scope: "mcp", code_challenge: challenge, code_challenge_method: "S256" }
    end

    def authorize_path(client)
      oauth_authorization_url(consent_params(client).merge(host: "app.localhost"))
    end

    def consent(client, redirect_uri: CLAUDE_CALLBACK)
      post oauth_authorization_path, params: consent_params(client, redirect_uri:)
      Rack::Utils.parse_query(URI.parse(response.location).query)["code"]
    end

    def exchange(client, code, redirect_uri: CLAUDE_CALLBACK)
      params = { grant_type: "authorization_code", code: code, client_id: client["client_id"], redirect_uri: redirect_uri, code_verifier: @verifier }
      params[:client_secret] = client["client_secret"] if client["client_secret"]
      post oauth_token_path, params: params
      response.parsed_body
    end

    def mcp_tools(access_token)
      post mcp_path, params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json,
        headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream", "MCP-Protocol-Version" => "2025-06-18", "Authorization" => "Bearer #{access_token}" }
      response.parsed_body.dig("result", "tools") if response.successful?
    end

  test "answers OpenAI's domain check with the plugin's token" do
    get "/.well-known/openai-apps-challenge"
    assert_response :success
    assert_equal Oauth::OpenaiChallengesController::TOKEN, response.body
    assert_equal "text/plain", response.media_type
  end
end
