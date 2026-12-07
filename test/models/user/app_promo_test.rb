require "test_helper"

class User::AppPromoTest < ActiveSupport::TestCase
  test "shown until the account signs in on the iOS app" do
    user = users(:other)
    assert_not user.native_app?
    assert user.app_promo?

    user.api_tokens.create!(device_name: "Chrome on Mac extension", platform: "extension")
    assert user.app_promo?

    user.api_tokens.create!(device_name: "iPhone", platform: "ios")
    assert user.native_app?
    assert_not user.app_promo?
  end

  test "dismissed for good" do
    user = users(:other)
    user.dismiss_app_promo
    assert_not user.reload.app_promo?
  end
end
