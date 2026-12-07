class Api::V1::TokensController < Api::V1::BaseController
  skip_before_action :authenticate, only: :create
  rate_limit to: 10, within: 3.minutes, by: -> { rate_limit_key }, only: :create, with: -> { render json: { error: "Too many attempts, try again later" }, status: :too_many_requests }

  # Signs a device in: the email address and the code it was sent
  # (POST /api/v1/login_codes) once, a token from then on.
  def create
    user = User.find_by(email_address: params[:email].to_s)
    user = LoginCode.authenticate(user, params[:code]) if user
    render json: { error: "That code didn't work" }, status: :unauthorized and return unless user

    token = user.api_tokens.new \
      device_name: params[:device_name].presence || "Unnamed device",
      platform: ApiToken.platform_for(params[:platform].to_s, user_agent: request.user_agent)
    if token.save
      render json: { token: token.token, user: { id: user.id, email_address: user.email_address } }, status: :created
    else
      render_errors(token)
    end
  end

  def destroy_current
    Current.api_token.destroy
    head :no_content
  end
end
