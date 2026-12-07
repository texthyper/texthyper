# JSON API for the iOS app and the browser extension: bearer tokens, no
# sessions or CSRF. See docs/openapi.yml.
class Api::V1::BaseController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods
  include ActionController::MimeResponds

  before_action :authenticate

  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Not found" }, status: :not_found
  end

  rescue_from ActionController::ParameterMissing do |error|
    render json: { error: error.message }, status: :bad_request
  end

  private
    def send_epub(epub)
      send_data epub.to_s, type: "application/epub+zip", filename: epub.filename, disposition: "attachment"
    end

    def authenticate
      authenticate_with_http_token { |token, _options| authenticate_by_token(token) }
      render json: { error: "Unauthorized" }, status: :unauthorized unless Current.user
    end

    def authenticate_by_token(token)
      if (api_token = ApiToken.authenticate(token))
        api_token.touch_last_used
        Current.api_token = api_token
        Current.user = api_token.user
      end
    end

    def current_user
      Current.user
    end

    # What the rate limiters count by (same rule as ApplicationController).
    def rate_limit_key
      ip = IPAddr.new(request.remote_ip)
      ip = ip.native if ip.ipv4_mapped?
      ip.ipv6? ? ip.mask(64).to_s : ip.to_s
    rescue IPAddr::Error
      request.remote_ip
    end

    def render_errors(record)
      render json: { errors: record.errors.full_messages }, status: :unprocessable_entity
    end

    def host
      request.base_url
    end

    def limit(default: 50, max: 200)
      params[:limit].to_i.clamp(1, max).then { |n| params[:limit].present? ? n : default }
    end
end
