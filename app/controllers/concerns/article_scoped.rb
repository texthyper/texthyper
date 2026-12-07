# For the controllers nested under an article (like, archive, tags, move,
# progress, retry): loads the article and answers with its updated row.
module ArticleScoped
  extend ActiveSupport::Concern

  included do
    before_action :set_article
  end

  private
    def set_article
      @article = Current.user.articles.find(params[:article_id])
    end

    # The row in a list and the toolbar in the reader are both replaced;
    # Turbo ignores whichever is not on the page.
    def respond_with_article(notice: nil)
      respond_to do |format|
        format.html { redirect_to url_from(params[:return_to]) || request.referer || root_path, notice: notice, status: :see_other }
        format.turbo_stream do
          @article.reload
          render turbo_stream: [
            leaves_list? ? turbo_stream.remove(@article) : turbo_stream.replace(@article, partial: "articles/article", locals: { article: @article }),
            turbo_stream.replace(helpers.dom_id(@article, :toolbar), partial: "articles/toolbar", locals: { article: @article })
          ]
        end
        format.json { render json: @article.as_json }
      end
    end

    # Archiving from Home or unliking from Liked takes the row out of the
    # list it was acted on from.
    def leaves_list?
      case URI.parse(request.referer.to_s).path
      when "/" then @article.archived?
      when "/liked" then !@article.liked?
      when "/archive" then !@article.archived?
      when "/failed" then !@article.failed?
      else false
      end
    rescue URI::InvalidURIError
      false
    end
end
