class Articles::LikesController < ApplicationController
  include ArticleScoped

  def create
    @article.like
    respond_with_article
  end

  def destroy
    @article.unlike
    respond_with_article
  end
end
