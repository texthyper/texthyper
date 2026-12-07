# The step after entering an email address: the six-digit code from the
# email (LoginCode). Only the browser that asked for the email can enter it,
# so a stranger cannot burn someone's guesses and the form cannot probe for
# accounts; opening the email on another device is what its link is for.
class LoginCodesController < ApplicationController
  WELCOME = "Welcome. Save your first article with the + button or ⌘K."

  allow_unauthenticated_access

  # A blunt backstop; the real cap on guessing is LoginCode::MAX_ATTEMPTS.
  rate_limit to: 10, within: 15.minutes, by: -> { rate_limit_key }, only: :create, with: -> { rejected }

  before_action :set_email

  layout "public"

  def new
  end

  def create
    user = User.find_by(email_address: @email_address)

    if user && LoginCode.authenticate(user, params[:code])
      session.delete(:login_code_email)
      first_login = user.sessions.none?
      start_new_session_for user
      redirect_to after_authentication_url, notice: (WELCOME if first_login)
    else
      rejected
    end
  end

  private
    def set_email
      @email_address = session[:login_code_email]
      redirect_to login_path unless @email_address
    end

    # Inline next to the field, not a flash. No "request a new code" here:
    # the page's own button does that, after its cooldown.
    def rejected
      @alert = "That code didn't work. Please check it and try again."
      render :new, status: :unprocessable_entity
    end
end
