# Step one of logging a device in: an email address gets a six-digit code
# (and a link) by email. Step two is POST /api/v1/tokens with the code.
#
# The answer is the same whether or not the address has an account, so the
# endpoint cannot be used to find out. A new address gets an account when
# sign-ups are open (User.signups_allowed?); when they are closed it gets
# the same 202 and no email.
class Api::V1::LoginCodesController < Api::V1::BaseController
  skip_before_action :authenticate

  rate_limit to: 10, within: 10.minutes, by: -> { rate_limit_key }, with: -> { rate_limited }
  rate_limit to: 5, within: 1.hour, by: -> { params[:email].to_s.downcase.strip.presence || "blank" }, name: "per_email", with: -> { rate_limited }

  def create
    email = params.require(:email).to_s
    user = User.find_by(email_address: email)

    if user
      user.send_login_email
    elsif User.signups_allowed?
      user = User.new(email_address: email)
      render_errors(user) and return unless user.save
      user.send_login_email(welcome: true)
    end

    render json: { sent: true, expires_in: LoginCode::EXPIRATION.to_i }, status: :accepted
  end

  private
    def rate_limited
      render json: { error: "Too many attempts, try again later" }, status: :too_many_requests
    end
end
