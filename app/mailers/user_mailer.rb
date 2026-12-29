class UserMailer < ApplicationMailer
  helper IphoneAppHelper

  # The login email: a six-digit code and a one-click link.
  def login_code
    login_email
  end

  # A new account's first login email, with a word on what to do next.
  def welcome
    login_email
  end

  # The code an app asks for before it deletes the account (User#send_deletion_code).
  def deletion_code
    @user = params[:user]
    @code = LoginCode.generate_for(@user)

    mail to: @user.email_address, subject: "#{@code} is your code to delete your Texthyper account"
  end

  private
    # The code leads the subject, so a lock-screen notification shows it.
    def login_email
      @user = params[:user]
      @code = LoginCode.generate_for(@user)
      @url = login_link_url(sid: @user.generate_token_for(:sign_in), then: params[:return_to])

      mail to: @user.email_address, subject: "#{@code} is your Texthyper code"
    end
end
