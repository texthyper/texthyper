class Api::V1::ArticlesController < Api::V1::BaseController
  before_action :set_article, only: %i[ show update destroy ]

  # Metadata only, newest saved first, keyset-paginated: next_cursor is
  # null on the last page.
  def index
    scope = current_user.articles.with_list_includes.in_state(params[:state])
    scope = scope.in_folder(current_user.folders.find(params[:folder_id])) if params[:folder_id].present?
    scope = scope.tagged(params[:tag]) if params[:tag].present?

    articles = Cursor.page(scope.order(saved_at: :desc, id: :desc), params[:cursor], limit: limit)
    render json: { articles: articles.map { |article| article.as_json(host: host) }, next_cursor: Cursor.next(articles, limit: limit) }
  end

  def show
    respond_to do |format|
      format.json { render json: @article.as_json(host: host, content: true).merge(highlights: @article.highlights.order(:created_at)) }
      format.epub { send_epub Epub.new(@article) }
    end
  end

  def create
    article = Article.save_url(
      current_user,
      url: params.require(:url), html: params[:html], title: params[:title],
      folder: (current_user.folders.find(params[:folder_id]) if params[:folder_id].present?),
      tags: params[:tags],
      via: Current.api_token.saved_via(user_agent: request.user_agent)
    )
    if article.persisted?
      status = article.previously_new_record? ? :created : :ok
      article.archive if truthy?(params[:archived])
      render json: article.as_json(host: host), status: status
    else
      render_errors(article)
    end
  end

  def update
    attributes = params.permit(:title, :excerpt, :liked, :archived, :folder_id, tags: [], progress: %i[ fraction position updated_at ])
    @article.transaction do
      @article.assign_attributes(attributes.slice(:title, :excerpt))
      @article.folder = attributes[:folder_id].present? ? current_user.folders.find(attributes[:folder_id]) : nil if attributes.key?(:folder_id)
      @article.save!
      truthy?(attributes[:liked]) ? @article.like : @article.unlike if attributes.key?(:liked)
      truthy?(attributes[:archived]) ? @article.archive : @article.unarchive if attributes.key?(:archived)
      @article.tag_names = attributes[:tags] if attributes.key?(:tags)
      if (progress = attributes[:progress])
        at = progress[:updated_at].present? ? Time.iso8601(progress[:updated_at]) : Time.current
        @article.update_progress(fraction: progress[:fraction], position: progress[:position], at: at)
      end
    end
    render json: @article.reload.as_json(host: host)
  rescue ActiveRecord::RecordInvalid
    render_errors(@article)
  rescue ArgumentError => error
    render json: { error: error.message }, status: :bad_request
  end

  def destroy
    @article.destroy
    head :no_content
  end

  private
    def set_article
      @article = current_user.articles.find(params[:id])
    end

    def truthy?(value)
      ActiveModel::Type::Boolean.new.cast(value)
    end
end
