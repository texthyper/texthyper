class Articles::MovesController < ApplicationController
  include ArticleScoped, FolderDestination

  def update
    folder = destination_folder
    @article.update!(folder: folder)
    notice = folder ? "Moved to #{folder.name}." : "Removed from its folder."

    if folder&.previously_new_record?
      redirect_back fallback_location: root_path, notice: notice, status: :see_other
    else
      respond_with_article(notice: notice)
    end
  end
end
