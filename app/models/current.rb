class Current < ActiveSupport::CurrentAttributes
  attribute :session, :api_token, :oauth_application, :user

  # The web signs in with a session, the API with a bearer token.
  def user
    super || session&.user
  end
end
