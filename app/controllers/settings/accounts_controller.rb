class Settings::AccountsController < ApplicationController
  include SettingsArea

  def show
    @api_tokens = current_user.api_tokens.order(:created_at)
    @connected_apps = Doorkeeper::Application.authorized_for(current_user).order(:created_at)
    @new_token = flash[:new_token]
  end

  def update
    if current_user.update(params.expect(user: [ :email_address ]))
      redirect_to settings_account_path, notice: "Email address updated. Login emails go there from now on."
    else
      redirect_to settings_account_path, alert: current_user.errors.full_messages.to_sentence
    end
  end

  # Without a password to ask for, the address typed back is the proof of
  # intent (on top of the confirmation dialog).
  def destroy
    unless params[:confirmation].to_s.strip.casecmp?(current_user.email_address)
      redirect_to settings_account_path, alert: "Type your email address to confirm." and return
    end
    user = current_user
    terminate_session
    user.destroy_later
    redirect_to login_path, notice: "Your account and everything in it has been deleted.", status: :see_other
  end
end
