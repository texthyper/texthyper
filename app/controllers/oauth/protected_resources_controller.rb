# OAuth Protected Resource Metadata (RFC 9728) for the MCP server, at
# /.well-known/oauth-protected-resource/mcp (and without the path, where
# older clients look). /mcp's 401 points here; the client reads which
# authorization server to sign in with.
class Oauth::ProtectedResourcesController < ActionController::API
  def show
    render json: {
      resource: mcp_url,
      authorization_servers: [ root_url.chomp("/") ],
      scopes_supported: Doorkeeper.config.scopes.to_a,
      bearer_methods_supported: %w[ header ],
      resource_name: "Texthyper",
      resource_documentation: mcp_docs_url(subdomain: false)
    }
  end
end
