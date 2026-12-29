# Log in or sign up (/login, /signup): one email form. An address we know
# gets a login code; a new one gets an account and the same code. Either way
# the email also carries a link for opening it on another device, and the
# browser only becomes a session once the code (LoginCodesController) or the
# link (Sessions::PasswordlessesController) is confirmed.
#
# Google and Apple sign-in are planned; they would join this page as
# buttons above the email form, with the last-used one marked.
class SessionsController < ApplicationController
  include HumanChallenge

  allow_unauthenticated_access only: %i[ new create ]

  rate_limit to: 10, within: 10.minutes, by: -> { rate_limit_key }, only: :create, with: -> { rate_limited }
  rate_limit to: 5, within: 1.hour, by: -> { params[:email_address].to_s.downcase.strip.presence || "blank" },
    name: "per_email", only: :create, with: -> { rate_limited }

  # After the rate limiters: the cheap local checks run before the siteverify call.
  verify_human "sign_in"

  layout "public"

  def new
    redirect_to root_path if authenticated?
    @email_address = params[:email]
  end

  def create
    @email_address = chosen_email_address
    user = User.find_by(email_address: @email_address)

    if user
      user.send_login_email(return_to: shelf_addition_path)
      sent_code(user)
    elsif !User.signups_allowed?
      @alert = "Sign-ups are closed on this instance."
      render :new, status: :unprocessable_entity
    elsif @suggestion = typo_suggestion
      render :new, status: :unprocessable_entity
    else
      user = User.new(email_address: @email_address)
      if user.save
        user.send_login_email(welcome: true, return_to: shelf_addition_path)
        flash[:signed_up] = true
        sent_code(user)
      else
        @alert = user.errors.full_messages.to_sentence
        render :new, status: :unprocessable_entity
      end
    end
  end

  def destroy
    terminate_session
    redirect_to login_path, status: :see_other
  end

  private
    # The email's link often opens in another browser than the one that asked
    # for it (X's in-app browser, then Safari), which knows nothing of the
    # shelf the visitor was adding, so the link carries it.
    def shelf_addition_path
      session[:return_to_after_authenticating].to_s.delete_prefix(root_url.chomp("/"))[SHELF_ADDITION_PATH]
    end

    # The suggestion's button sends the address as typed with use_suggestion.
    def chosen_email_address
      typed = params[:email_address].to_s
      params[:use_suggestion].present? && EmailAddress.new(typed).suggestion || typed
    end

    # A new address that looks mistyped gets one "Did you mean" first.
    # Continue on that page (checked_email_address unchanged) keeps the address
    # as typed, unless it cannot work at all, which User then refuses.
    def typo_suggestion
      email = EmailAddress.new(@email_address)
      @incomplete = !email.complete?
      email.suggestion unless email.complete? && params[:checked_email_address] == @email_address
    end

    # Only this browser can enter the code (see LoginCodesController). The
    # same address again is the code page's "Send a new code".
    def sent_code(user)
      flash[:code_resent] = true if session[:login_code_email] == user.email_address
      session[:login_code_email] = user.email_address
      redirect_to new_login_code_path
    end

    def human_challenge
      { url: login_path, method: :post, turnstile_action: "sign_in", fields: params.permit(:email_address, :checked_email_address, :use_suggestion).to_h.compact_blank }
    end

    def rate_limited
      @email_address = params[:email_address]
      @alert = "Too many attempts. Please wait a few minutes and try again."
      render :new, status: :too_many_requests
    end
end
