# Adds a stack, or the one article in ?item=, to the reader's library. The
# stack's page posts here on the apex. Without a session that goes to the app
# host's #new, which has the visitor log in or sign up first and comes back
# to add the articles, like the bookmarklet's /save.
class Stacks::AdditionsController < ApplicationController
  allow_unauthenticated_access only: :create

  before_action :set_items

  def new
    added = @stack.add_to(Current.user, items: @items)
    redirect_to root_path, notice: notice_for(added)
  end

  def create
    if authenticated?
      @stack.add_to(Current.user, items: @items)
      redirect_to stack_path(@stack.username, @stack), status: :see_other
    elsif turbo_frame_request? # Logged out since the page loaded; Turbo can't follow a redirect to the app host.
      render :login, status: :unauthorized, layout: false
    else
      redirect_to login_first_url, status: :see_other, allow_other_host: true
    end
  end

  private
    def set_items
      @stack = Stack.find(params[:username], params[:stack_id])
      @items = params[:item].present? ? [ @stack.find_item(params[:item]) ] : @stack.items
    end

    helper_method def login_first_url
      new_stack_addition_url(@stack.username, @stack, item: params[:item].presence, subdomain: "app")
    end

    def notice_for(added)
      case added.size
      when 0 then @items.one? ? "That article was already in your library." : "All #{@items.size} were already in your library."
      when 1 then "Added #{added.first.display_title.truncate(60)} to your library."
      else "Added #{added.size} articles to your library, in the folder #{@stack.folder}."
      end
    end
end
