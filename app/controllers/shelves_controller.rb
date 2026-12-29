# A curated reading list to add to your library (Shelf), on the apex.
class ShelvesController < ApplicationController
  allow_unauthenticated_access
  layout "marketing"

  def show
    @shelf = Shelf.find(params[:username], params[:id])
    @saved = @shelf.items_saved_by(authenticated? ? Current.user : nil)
  end
end
