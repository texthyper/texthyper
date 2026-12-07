# The apps signed in to the MCP server with OAuth (ChatGPT, Claude), listed
# under API tokens in Settings. Disconnecting one revokes its tokens, so its
# next request is turned away.
class Settings::ConnectedAppsController < ApplicationController
  def destroy
    application = Doorkeeper::Application.authorized_for(current_user).find(params[:id])
    Doorkeeper::Application.revoke_tokens_and_grants_for(application.id, current_user)
    redirect_to settings_account_path(anchor: "connected_apps"), notice: "#{application.name} disconnected.", status: :see_other
  end
end
