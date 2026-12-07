class Settings::ExportsController < ApplicationController
  def create
    current_user.exports.destroy_all
    export = current_user.exports.create!(with_images: params[:with_images] != "0")
    export.build_later
    redirect_to settings_library_path, notice: "Preparing your export. This page updates when it is ready."
  end

  def show
    export = current_user.exports.find(params[:id])
    head :not_found and return unless export.done? && export.file.attached?
    redirect_to rails_storage_redirect_path(export.file, disposition: "attachment"), allow_other_host: true
  end

  def destroy
    current_user.exports.find(params[:id]).destroy
    redirect_to settings_library_path, notice: "Export deleted.", status: :see_other
  end
end
