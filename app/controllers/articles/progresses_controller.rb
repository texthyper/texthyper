class Articles::ProgressesController < ApplicationController
  include ArticleScoped

  def update
    @article.update_progress(fraction: params[:fraction], position: params[:position])
    head :no_content
  end
end
