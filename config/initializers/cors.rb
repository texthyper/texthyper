# The API authenticates with bearer tokens, never cookies, so any origin
# (the browser extension's, a web client's) may call it. The same goes for
# the MCP server and the OAuth endpoints a browser-based MCP client signs in
# through; the consent page itself is a normal page, not called by scripts.
Rails.application.config.middleware.insert_before 0, Rack::Cors do
  allow do
    origins "*"
    resource "/api/*", headers: :any, methods: %i[ get post patch put delete options ], expose: %w[ Location ]
    resource "/mcp", headers: :any, methods: %i[ get post delete options ], expose: %w[ WWW-Authenticate Mcp-Session-Id ]
    resource "/.well-known/oauth-*", headers: :any, methods: %i[ get options ]
    resource "/oauth/token", headers: :any, methods: %i[ post options ]
    resource "/oauth/revoke", headers: :any, methods: %i[ post options ]
    resource "/oauth/registrations", headers: :any, methods: %i[ post options ]
  end
end
