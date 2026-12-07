# Theme, list density, thumbnails and reader text settings, saved as
# they change from the appearance and text menus.
class Settings::AppearancesController < ApplicationController
  def update
    current_user.update_preferences(params.expect(appearance: User::Preferences::DEFAULTS.keys))
    respond_to do |format|
      format.html { redirect_back fallback_location: root_path }
      format.json { render json: current_user.effective_preferences }
    end
  end
end
