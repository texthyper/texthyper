class HighlightsController < ApplicationController
  before_action :set_article, only: %i[ index create ]
  before_action :set_highlight, only: %i[ update destroy ]

  def index
    render json: @article.highlights.order(:created_at)
  end

  def create
    @highlight = @article.highlights.new(highlight_params)
    if @highlight.save
      render json: @highlight, status: :created
    else
      render json: { errors: @highlight.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def update
    if @highlight.update(highlight_params.slice(:color, :comment))
      render json: @highlight
    else
      render json: { errors: @highlight.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def destroy
    @highlight.destroy
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.remove(@highlight) }
      format.html { redirect_back fallback_location: notes_path, notice: "Highlight deleted.", status: :see_other }
      format.json { head :no_content }
    end
  end

  private
    def set_article
      @article = current_user.articles.find(params[:article_id])
    end

    def set_highlight
      @highlight = current_user.highlights.find(params[:id])
    end

    def highlight_params
      params.expect(highlight: [ :content_version, :color, :comment, quote: %i[ exact prefix suffix ], position: %i[ start end ] ])
    end
end
