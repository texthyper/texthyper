# Every highlight and comment across all articles, most recently noted
# article first.
class NotesController < ApplicationController
  include Pagy::Method

  before_action :load_sidebar

  def index
    @query = params[:q].to_s.strip
    highlights = current_user.highlights
    highlights = highlights.where("highlights.quote->>'exact' ILIKE :q OR highlights.comment ILIKE :q", q: "%#{Highlight.sanitize_sql_like(@query)}%") if @query.present?

    latest = highlights.group(:article_id).select("article_id, MAX(created_at) AS noted_at")
    articles = current_user.articles.joins("INNER JOIN (#{latest.to_sql}) notes ON notes.article_id = articles.id").reorder("notes.noted_at DESC")
    @pagy, @articles = pagy(articles.with_list_includes, limit: 20)
    @highlights = highlights.where(article_id: @articles.map(&:id)).order(:created_at).group_by(&:article_id)
  end
end
