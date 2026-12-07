# Where the bookmarklet sends the browser: saves ?url= and shows Home.
class SavesController < ApplicationController
  def new
    article = Article.save_url(current_user, url: params[:url], title: params[:title], via: "bookmarklet")
    if article.persisted?
      redirect_to root_path, notice: "Saved #{article.display_title.truncate(60)}."
    else
      redirect_to root_path, alert: article.errors.full_messages.to_sentence
    end
  end
end
