# The "switch from" pages on the apex: one per app people leave for
# Texthyper, with what carries over and how to bring a library across.
class AlternativesController < ApplicationController
  allow_unauthenticated_access
  layout "marketing"

  def index
    @alternatives = Alternative.all
  end

  def show
    @alternative = Alternative.find(params[:id])
  end
end
