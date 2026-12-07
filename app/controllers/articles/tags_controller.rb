class Articles::TagsController < ApplicationController
  include ArticleScoped

  def create
    @article.add_tag(params[:name])
    respond_with_article
  end

  def destroy
    @article.remove_tag(Current.user.tags.find(params[:id]))
    respond_with_article
  end
end
