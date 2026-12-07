class Api::V1::HighlightsController < Api::V1::BaseController
  before_action :set_article, only: %i[ index create ]
  before_action :set_highlight, only: %i[ update destroy card ]

  def index
    render json: @article.highlights.order(:created_at)
  end

  def create
    highlight = @article.highlights.new(highlight_params)
    if highlight.save
      render json: highlight, status: :created
    else
      render_errors(highlight)
    end
  end

  def update
    if @highlight.update(highlight_params)
      render json: @highlight
    else
      render_errors(@highlight)
    end
  end

  def destroy
    @highlight.destroy
    head :no_content
  end

  # The highlight as a share image (PNG). ?size=square|story|wide,
  # ?theme=paper|ink, ?note=0 to leave the comment off.
  def card
    card = Highlight::Card.new(@highlight, size: params[:size], theme: params[:theme], note: params[:note] != "0")
    send_data card.to_png, type: "image/png", filename: card.filename, disposition: "inline"
  end

  private
    def set_article
      @article = current_user.articles.find(params[:article_id])
    end

    def set_highlight
      @highlight = current_user.highlights.find(params[:id])
    end

    def highlight_params
      params.permit(:content_version, :color, :comment, quote: %i[ exact prefix suffix ], position: %i[ start end ])
    end
end
