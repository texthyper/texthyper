class Settings::ImportsController < ApplicationController
  def create
    import = current_user.imports.new(source: params[:source].presence || "auto", file: params[:file], filename: params[:file]&.original_filename.to_s.truncate(200))
    if import.save
      import.run_later
      redirect_back_or_to settings_library_path, notice: "Importing #{import.filename}. Articles appear as they are saved; extraction follows."
    else
      redirect_back_or_to settings_library_path, alert: import.errors.full_messages.to_sentence
    end
  end

  def destroy
    current_user.imports.find(params[:id]).destroy
    redirect_to settings_library_path, status: :see_other
  end
end
