class Settings::ApiTokensController < ApplicationController
  def create
    token = current_user.api_tokens.new(params.expect(api_token: [ :device_name ]))
    if token.save
      flash[:new_token] = token.token
      redirect_to settings_account_path, notice: "Token created. Copy it now; it won't be shown again."
    else
      redirect_to settings_account_path, alert: token.errors.full_messages.to_sentence
    end
  end

  def destroy
    current_user.api_tokens.find(params[:id]).destroy
    redirect_to settings_account_path, notice: "Token revoked.", status: :see_other
  end
end
