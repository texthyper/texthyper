# OAuth Authorization Server Metadata (RFC 8414) describing Doorkeeper, at
# /.well-known/oauth-authorization-server. The issuer is the app host.
class Oauth::AuthorizationServersController < ActionController::API
  def show
    render json: {
      issuer: root_url.chomp("/"),
      authorization_endpoint: oauth_authorization_url,
      token_endpoint: oauth_token_url,
      registration_endpoint: oauth_registrations_url,
      revocation_endpoint: oauth_revoke_url,
      response_types_supported: %w[ code ],
      grant_types_supported: %w[ authorization_code refresh_token ],
      code_challenge_methods_supported: Doorkeeper.config.pkce_code_challenge_methods_supported,
      token_endpoint_auth_methods_supported: Oauth::RegistrationsController::TOKEN_ENDPOINT_AUTH_METHODS,
      revocation_endpoint_auth_methods_supported: Oauth::RegistrationsController::TOKEN_ENDPOINT_AUTH_METHODS,
      scopes_supported: Doorkeeper.config.scopes.to_a,
      service_documentation: mcp_docs_url(subdomain: false)
    }
  end
end
