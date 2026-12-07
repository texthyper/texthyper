# OAuth Dynamic Client Registration (RFC 7591): ChatGPT, Claude and other
# MCP clients get a client_id here without anyone creating an app by hand.
# What a client asks for beyond its name and redirect URIs is ignored: every
# app gets the one scope, mcp.
class Oauth::RegistrationsController < ActionController::API
  TOKEN_ENDPOINT_AUTH_METHODS = %w[ client_secret_basic client_secret_post none ]
  MAX_REDIRECT_URIS = 10
  MAX_REDIRECT_URI_BYTES = 2.kilobytes

  # Generous: ChatGPT and Claude register from their own servers, so one
  # address stands for every user connecting through them.
  rate_limit to: 300, within: 1.hour, by: -> { request.remote_ip },
    with: -> { render json: { error: "too_many_requests" }, status: :too_many_requests }

  def create
    unless token_endpoint_auth_method.in?(TOKEN_ENDPOINT_AUTH_METHODS)
      return render_error("invalid_client_metadata", "token_endpoint_auth_method must be one of: #{TOKEN_ENDPOINT_AUTH_METHODS.join(", ")}")
    end

    if redirect_uris.size > MAX_REDIRECT_URIS || redirect_uris.any? { it.bytesize > MAX_REDIRECT_URI_BYTES }
      return render_error("invalid_redirect_uri", "At most #{MAX_REDIRECT_URIS} redirect_uris of #{MAX_REDIRECT_URI_BYTES} bytes each")
    end

    application = Doorkeeper::Application.new(
      name: params[:client_name].to_s.squish.first(100).presence || "MCP client",
      redirect_uri: redirect_uris.join("\n"),
      scopes: Doorkeeper.config.default_scopes.to_s,
      confidential: token_endpoint_auth_method != "none"
    )

    if application.save
      render json: registration(application), status: :created
    else
      render_error(application.errors.include?(:redirect_uri) ? "invalid_redirect_uri" : "invalid_client_metadata", application.errors.full_messages.to_sentence)
    end
  end

  private
    def token_endpoint_auth_method
      params[:token_endpoint_auth_method].presence || "client_secret_basic"
    end

    def redirect_uris
      Array(params[:redirect_uris]).grep(String)
    end

    def render_error(error, description)
      render json: { error: error, error_description: description }, status: :bad_request
    end

    def registration(application)
      {
        client_id: application.uid,
        client_secret: (application.plaintext_secret if application.confidential?),
        client_id_issued_at: application.created_at.to_i,
        client_secret_expires_at: (0 if application.confidential?),
        client_name: application.name,
        redirect_uris: application.redirect_uri.split,
        grant_types: %w[ authorization_code refresh_token ],
        response_types: %w[ code ],
        token_endpoint_auth_method: application.confidential? ? token_endpoint_auth_method : "none",
        scope: application.scopes.to_s
      }.compact
    end
end
