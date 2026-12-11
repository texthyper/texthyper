require "test_helper"

class OnboardingUnsubscriptionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    host! "app.localhost"
    @user = users(:other)
    @token = @user.generate_token_for(:onboarding_unsubscribe)
  end

  test "the link asks before it unsubscribes" do
    get onboarding_unsubscription_path(token: @token)
    assert_response :success
    assert_nil @user.reload.onboarding_unsubscribed_at
  end

  test "posting unsubscribes, as a mail app's one-click button does" do
    post onboarding_unsubscription_path(token: @token)
    assert_response :success
    assert @user.reload.onboarding_unsubscribed_at
  end

  test "a bad token is not found" do
    get onboarding_unsubscription_path(token: "nope")
    assert_response :not_found
  end
end
