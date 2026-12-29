# Adds a shelf, or the one article in ?item=, to the reader's library. The
# shelf's page posts here on the apex. Without a session that goes to the app
# host's #new, which has the visitor log in or sign up first and comes back
# to add the articles, like the bookmarklet's /save.
class Shelves::AdditionsController < ApplicationController
  allow_unauthenticated_access only: :create

  before_action :set_items

  def new
    added = @shelf.add_to(Current.user, items: @items)
    redirect_to root_path, notice: notice_for(added)
  end

  def create
    if authenticated?
      @shelf.add_to(Current.user, items: @items)
      redirect_to shelf_path(@shelf.username, @shelf), status: :see_other
    elsif turbo_frame_request? # Logged out since the page loaded; Turbo can't follow a redirect to the app host.
      render :login, status: :unauthorized, layout: false
    else
      redirect_to login_first_url, status: :see_other, allow_other_host: true
    end
  end

  private
    def set_items
      @shelf = Shelf.find(params[:username], params[:shelf_id])
      @items = params[:item].present? ? [ @shelf.find_item(params[:item]) ] : @shelf.items
    end

    helper_method def login_first_url
      new_shelf_addition_url(@shelf.username, @shelf, item: params[:item].presence, subdomain: "app")
    end

    def notice_for(added)
      case added.size
      when 0 then @items.one? ? "That article was already in your library." : "All #{@items.size} were already in your library."
      when 1 then "Added #{added.first.display_title.truncate(60)} to your library."
      else "Added #{added.size} articles to your library."
      end
    end
end
