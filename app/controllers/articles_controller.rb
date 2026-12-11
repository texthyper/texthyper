class ArticlesController < ApplicationController
  include Pagy::Method

  before_action :load_sidebar, only: :index
  before_action :set_article, only: %i[ show update destroy ]

  LISTS = %w[ articles#index folders#show tags#show search#index ]

  # Home (unread), Liked, Archive and Couldn't save; sorted and paginated. The sort sticks in the session.
  def index
    @state = params[:state].presence_in(%w[liked archived failed]) || "unread"
    @sort = session[:sort] = params[:sort].presence_in(Article::SORTS) || session[:sort] || "newest"
    @list = ArticleList.new(current_user, state: @state, sort: @sort)
    @pagy, @articles = pagy(@list.articles.with_list_includes, limit: 50)
    render_list
  end

  def show
    respond_to do |format|
      format.html { @highlights = @article.highlights.order(:created_at) }
      format.epub { send_epub Epub.new(@article) }
      format.md { send_data @article.highlights_markdown, type: "text/markdown; charset=utf-8", disposition: "inline" }
    end
  end

  def create
    @article = Article.save_url(current_user, url: params.dig(:article, :url) || params[:url], title: params.dig(:article, :title), html: params[:html], via: "web")

    if @article.persisted?
      respond_to do |format|
        format.html { redirect_to root_path, notice: "Saved. Extracting the article…" }
        format.turbo_stream
      end
    else
      respond_to do |format|
        format.html { redirect_to root_path, alert: @article.errors.full_messages.to_sentence }
        format.turbo_stream { render turbo_stream: turbo_stream.update("add_link_errors", @article.errors.full_messages.to_sentence), status: :unprocessable_entity }
      end
    end
  end

  def update
    if @article.update(params.expect(article: [ :title, :url, :excerpt ]))
      respond_to do |format|
        format.html { redirect_back fallback_location: root_path, notice: "Saved." }
        format.turbo_stream { render_row }
      end
    else
      respond_to do |format|
        format.html { redirect_back fallback_location: root_path, alert: @article.errors.full_messages.to_sentence }
        format.turbo_stream { render turbo_stream: turbo_stream.update(dom_id(@article, :edit_errors), @article.errors.full_messages.to_sentence), status: :unprocessable_entity }
      end
    end
  end

  def destroy
    @article.destroy

    if return_to = url_from(params[:return_to])
      redirect_to return_to, notice: "Deleted.", status: :see_other
    else
      respond_to do |format|
        format.html { redirect_to root_path, notice: "Deleted.", status: :see_other }
        format.turbo_stream { render turbo_stream: turbo_stream.remove(@article) }
      end
    end
  end

  private
    def set_article
      @article = current_user.articles.find(params[:id])
    end

    # The list the reader was opened from: Back and Archive return to it.
    def back_path
      @back_path ||= list_referer || (@article.archived? ? archive_path : root_path)
    end
    helper_method :back_path

    def list_referer
      referer = URI.parse(request.referer.to_s)
      return unless referer.host == request.host

      route = Rails.application.routes.recognize_path(referer.to_s)
      [ referer.path.squeeze("/"), referer.query ].compact.join("?") if "#{route[:controller]}##{route[:action]}".in?(LISTS)
    rescue URI::InvalidURIError, ActionController::RoutingError
      nil
    end

    def render_row
      render turbo_stream: turbo_stream.replace(@article, partial: "articles/article", locals: { article: @article })
    end
end
