# Step one of deleting the account from an app: the code goes to the
# account's address. Step two is DELETE /api/v1/me with it.
class Api::V1::DeletionCodesController < Api::V1::BaseController
  rate_limit to: 5, within: 1.hour, by: -> { current_user.id }, with: -> { render json: { error: "Too many attempts, try again later" }, status: :too_many_requests }

  def create
    current_user.send_deletion_code
    render json: { sent: true, expires_in: LoginCode::EXPIRATION.to_i }, status: :accepted
  end
end
