# OAuth 2.1 sign-in for the MCP server (docs/mcp.md). ChatGPT and Claude
# register themselves (Oauth::RegistrationsController), send the user to the
# consent page behind the normal passwordless login, and trade the code for
# a token that /mcp takes beside th_ tokens. The tokens are good for nothing
# else: the JSON API only takes th_ tokens.
Doorkeeper.configure do
  orm :active_record

  # ApplicationController's require_authentication has already sent anyone
  # signed out to log in, and back here afterwards.
  base_controller "ApplicationController"
  resource_owner_authenticator { Current.user }

  default_scopes :mcp
  enforce_configured_scopes

  grant_flows %w[ authorization_code ]
  use_refresh_token

  # Every client is public or as good as (anyone can register one), so a
  # code is worthless without the verifier that goes with it.
  force_pkce
  pkce_code_challenge_methods %w[ S256 ]

  # Stored as SHA-256 digests, like th_ tokens.
  hash_token_secrets
  hash_application_secrets

  # Native clients (Claude Code, Cursor) wait for the code on a loopback port.
  force_ssl_in_redirect_uri { |uri| uri.host != "localhost" && !Doorkeeper::OAuth::Helpers::URIChecker.loopback_uri?(uri) }

  realm "Texthyper"
end
