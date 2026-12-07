# The MCP server's Streamable HTTP endpoint (docs/mcp.md). Stateless: every
# POST is self-contained, so it runs across Puma workers without session
# affinity. Authenticates like the JSON API, with the same th_ tokens, or
# with the access token of an OAuth sign-in (ChatGPT, Claude).
class McpController < Api::V1::BaseController
  REQUESTS_PER_MINUTE = 120

  # Someone opening the URL in a browser lands on the page about it.
  prepend_before_action :redirect_browsers_to_docs, if: -> { request.get? && request.headers["Accept"].to_s.exclude?("text/event-stream") }

  rate_limit to: REQUESTS_PER_MINUTE, within: 1.minute, by: -> { Current.user.id }, with: -> { render_rate_limited }

  def handle
    transport = MCP::Server::Transports::StreamableHTTPTransport.new(
      McpServer.server(host: host, user_agent: request.user_agent),
      stateless: true,
      enable_json_response: true,
      # A fresh transport per request renders a buffered body, so no SSE
      # stream can be held open.
      serve_subscriptions_listen: false,
      # Host and Origin checks guard local loopback servers against DNS
      # rebinding; this is a public HTTPS endpoint with bearer tokens.
      dns_rebinding_protection: false
    )

    status, headers, body = transport.handle_request(request)
    self.status = status
    headers.each { |name, value| response.set_header(name, value) }
    # Notifications get a 202 without a Content-Type.
    response.set_header("Content-Type", "application/json") if (headers["Content-Type"] || headers["content-type"]).blank?
    self.response_body = body
  end

  private
    def authenticate_by_token(token)
      super || authenticate_by_oauth_token(token)
    end

    def authenticate_by_oauth_token(token)
      access_token = Doorkeeper::AccessToken.by_token(token)
      if access_token&.accessible?
        # The refresh token this one was traded for stops working now that
        # the client is known to have the new pair.
        access_token.revoke_previous_refresh_token!
        Current.oauth_application = access_token.application
        Current.user = User.find(access_token.resource_owner_id)
      end
    end

    # MCP clients find the OAuth sign-in from this challenge (RFC 9728).
    def authenticate
      super
      response.set_header("WWW-Authenticate", %(Bearer realm="Texthyper", resource_metadata="#{oauth_protected_resource_url(resource: "mcp")}")) if performed?
    end

    def redirect_browsers_to_docs
      redirect_to mcp_docs_url(subdomain: false), allow_other_host: true
    end

    def render_rate_limited
      response.set_header("Retry-After", "60")
      render json: { error: "Rate limit exceeded (#{REQUESTS_PER_MINUTE} requests per minute). Wait a minute and retry." }, status: :too_many_requests
    end
end
