class Articles::RetriesController < ApplicationController
  include ArticleScoped

  def create
    @article.retry_extraction
    respond_with_article(notice: "Trying again…")
  end
end
