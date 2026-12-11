# Stops the emails after signup (User::Onboarding) from the link in their
# footer, signed in or not. The page asks first, so a mail scanner that
# follows the link unsubscribes nobody; mail apps' own Unsubscribe button
# POSTs straight here (RFC 8058) without a form's CSRF token.
class OnboardingUnsubscriptionsController < ApplicationController
  allow_unauthenticated_access
  skip_forgery_protection only: :create
  layout "public"

  before_action :set_user

  def show
  end

  def create
    @user.unsubscribe_from_onboarding
    render :show
  end

  private
    def set_user
      @user = User.find_by_token_for(:onboarding_unsubscribe, params[:token]) or head :not_found
    end
end
