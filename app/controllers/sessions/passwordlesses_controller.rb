# The one-click link in a login email (/login/link?sid=…). GET shows a
# confirmation page that submits itself, so a link scanner's prefetch signs
# nobody in; PATCH verifies the token and starts the session.
class Sessions::PasswordlessesController < ApplicationController
  include HumanChallenge

  allow_unauthenticated_access

  rate_limit to: 10, within: 10.minutes, by: -> { rate_limit_key }, only: :update,
    with: -> { redirect_to login_path, alert: "Too many login attempts from your network. Wait ten minutes and open the link again." }

  before_action :set_user

  # After the rate limiter and the token check: the siteverify call is the expensive step.
  verify_human "sign_in_link", only: :update

  layout "public"

  def edit
    @auto_submit = !authenticated? || Current.user == @user

    response.cache_control.replace(no_store: true)
    # Keeps the Origin header the forgery check needs but drops the query
    # string (the token) from the referrer.
    response.headers["Referrer-Policy"] = "origin"
  end

  def update
    first_login = @user.sessions.none?
    start_new_session_for @user
    return_to = after_authentication_url
    redirect_to params[:then].to_s[STACK_ADDITION_PATH] || return_to, notice: (LoginCodesController::WELCOME if first_login)
  end

  private
    def set_user
      @user = User.find_by_token_for!(:sign_in, params[:sid].to_s)
    rescue ActiveSupport::MessageVerifier::InvalidSignature, ActiveRecord::RecordNotFound
      redirect_to login_path, alert: "That login link is invalid or has expired."
    end

    def human_challenge
      { url: login_link_path, method: :patch, turnstile_action: "sign_in_link", fields: { sid: params[:sid].to_s, then: params[:then].to_s } }
    end
end
