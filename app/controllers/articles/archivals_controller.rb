class Articles::ArchivalsController < ApplicationController
  include ArticleScoped

  def create
    @article.archive
    respond_with_article(notice: "Archived", undo: article_archival_path(@article, format: :html))
  end

  def destroy
    @article.unarchive
    respond_with_article(notice: "Moved back to Home.")
  end
end
