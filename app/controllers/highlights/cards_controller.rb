# A highlight as a shareable PNG (Highlight::Card), in three sizes and two
# themes, with or without the note.
class Highlights::CardsController < ApplicationController
  def show
    highlight = current_user.highlights.find(params[:highlight_id])
    card = Highlight::Card.new(highlight, size: params[:size], theme: params[:theme], note: params[:note] != "0")
    return unless stale?(etag: [ highlight, card.size, card.theme, params[:note] ], public: false)
    send_data card.to_png, type: "image/png", filename: card.filename, disposition: params[:download] ? "attachment" : "inline"
  end
end
