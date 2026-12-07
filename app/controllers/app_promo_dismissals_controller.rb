class AppPromoDismissalsController < ApplicationController
  def create
    current_user.dismiss_app_promo
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.remove("app_promo") }
      format.html { redirect_back fallback_location: root_path }
    end
  end
end
