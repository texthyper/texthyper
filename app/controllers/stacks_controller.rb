# A curated reading list to add to your library (Stack), on the apex.
class StacksController < ApplicationController
  allow_unauthenticated_access
  layout "marketing"

  def show
    @stack = Stack.find(params[:username], params[:id])
    @saved = @stack.items_saved_by(authenticated? ? Current.user : nil)
    @folder = @stack.folder_of(Current.user) if authenticated?
  end
end
