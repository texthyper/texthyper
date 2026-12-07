class SearchController < ApplicationController
  include Pagy::Method

  before_action :load_sidebar

  def index
    @query = params[:q].to_s.strip
    respond_to do |format|
      format.html do
        scope = @query.present? ? current_user.articles.search(@query).with_search_snippets(@query).with_list_includes : current_user.articles.none
        @pagy, @articles = pagy(scope, limit: 50)
      end
      format.json do
        articles = @query.present? ? current_user.articles.search(@query, prefix: true).limit(8) : []
        render json: { articles: articles.map { |a| { id: a.id, title: a.display_title, domain: a.domain, path: article_path(a) } } }
      end
    end
  end
end
