# The consent page an MCP client sends the user to (/oauth/authorize), in
# the login pages' layout: logging in, or signing up, leads straight here.
class Oauth::AuthorizationsController < Doorkeeper::AuthorizationsController
  layout "public"
end
