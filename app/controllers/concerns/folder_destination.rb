# Where a move goes: an existing folder (folder_id), or one named on the
# spot (folder_name), made if the user has none by that name.
module FolderDestination
  private
    def destination_folder
      if params[:folder_name].present?
        Current.user.folders.find_or_create_by!(name: params[:folder_name])
      elsif params[:folder_id].present?
        Current.user.folders.find(params[:folder_id])
      end
    end
end
