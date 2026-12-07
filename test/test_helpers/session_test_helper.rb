module SessionTestHelper
  def sign_in_as(user)
    Current.session = user.sessions.create!

    ActionDispatch::TestRequest.create.cookie_jar.tap do |cookie_jar|
      cookie_jar.signed[:session_id] = Current.session.id
      # For the whole domain, as the app sets it: sent to app.localhost and
      # to the apex alike.
      cookies.merge("session_id=#{cookie_jar[:session_id]}; domain=localhost")
    end
  end

  def sign_out
    Current.session&.destroy!
    cookies.delete("session_id")
  end
end

ActiveSupport.on_load(:action_dispatch_integration_test) do
  include SessionTestHelper

  # The app answers on app.localhost (config/routes.rb); tests of the
  # marketing page switch to the apex themselves with host! "localhost".
  setup { host! "app.localhost" }
end
