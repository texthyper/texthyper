# The public pages on the apex, for search engines (linked from robots.txt).
class SitemapsController < ApplicationController
  allow_unauthenticated_access

  def show
    @alternatives = Alternative.all
    @shelves = Shelf.all
  end
end
