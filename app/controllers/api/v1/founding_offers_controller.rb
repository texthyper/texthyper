# Whether signing up is still free for good, for the apps' sign-in screens.
class Api::V1::FoundingOffersController < Api::V1::BaseController
  skip_before_action :authenticate

  def show
    expires_in 1.minute, public: true
    render json: { open: User.signups_allowed? && User.founding_open?, limit: User.founding_limit }
  end
end
