class Api::V1::MesController < Api::V1::BaseController
  def show
    render json: {
      id: current_user.id,
      email_address: current_user.email_address,
      preferences: current_user.effective_preferences,
      counts: {
        unread: current_user.articles.unread.count,
        liked: current_user.articles.liked.count,
        archived: current_user.articles.archived.count,
        highlights: current_user.highlights.count
      },
      revision: Article.current_revision,
      device_name: Current.api_token.device_name
    }
  end

  def update
    current_user.update_preferences(params.require(:preferences).permit(*User::Preferences::DEFAULTS.keys))
    render json: current_user.effective_preferences
  end

  # Needs the code from POST /me/deletion_code, so a token on its own can't.
  def destroy
    unless LoginCode.authenticate(current_user, params[:code])
      render json: { error: "That code didn't work" }, status: :unprocessable_entity and return
    end
    current_user.destroy_later
    head :no_content
  end
end
