class Current < ActiveSupport::CurrentAttributes
  attribute :session, :api_token, :oauth_application, :user

  # The web signs in with a session, the API with a bearer token.
  def user
    super || session&.user
  end

  def session=(session)
    super
    identify_to_sentry
  end

  def user=(user)
    super
    identify_to_sentry
  end

  private
    def identify_to_sentry
      Sentry.set_user(id: user.id, email: user.email_address) if user
    end
end
