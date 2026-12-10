# One of the user's highlights, picked at random, with its article: what the
# browser extension's new tab page shows.
class Api::V1::Highlights::RandomsController < Api::V1::BaseController
  def show
    highlight = current_user.highlights.includes(:article).order(Arel.sql("RANDOM()")).first!
    render json: highlight.as_json.merge(article: highlight.article)
  end
end
