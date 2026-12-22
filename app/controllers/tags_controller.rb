class TagsController < ApplicationController
  include Pagy::Method

  before_action :load_sidebar, only: :show
  before_action :set_tag

  def show
    @sort = session[:sort] = params[:sort].presence_in(Article::SORTS) || session[:sort] || "newest"
    @list = ArticleList.new(current_user, tag: @tag.name, sort: @sort)
    @pagy, @articles = pagy(@list.articles.with_list_includes, limit: 50)
    render_list
  end

  def destroy
    @tag.destroy
    redirect_to return_path || root_path, notice: "Tag deleted.", status: :see_other
  end

  private
    def set_tag
      @tag = current_user.tags.where("lower(name) = ?", params[:name].to_s.downcase).first!
    end
end
