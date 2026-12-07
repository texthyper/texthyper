class SetupStepsController < ApplicationController
  def destroy
    @step = params[:id].presence_in(User::Setup::SETUP_STEPS) or raise ActiveRecord::RecordNotFound
    current_user.dismiss_setup_step(@step)

    respond_to do |format|
      format.html { redirect_to root_path, status: :see_other }
      format.turbo_stream
    end
  end
end
