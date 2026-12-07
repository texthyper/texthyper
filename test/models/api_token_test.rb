require "test_helper"

class ApiTokenTest < ActiveSupport::TestCase
  test "generates a token once and stores only its digest" do
    token = users(:marc).api_tokens.create!(device_name: "iPad")
    assert_match(/\Ath_[1-9A-HJ-NP-Za-km-z]{40}\z/, token.token)
    assert_equal Digest::SHA256.hexdigest(token.token), token.token_digest
    assert_equal token, ApiToken.authenticate(token.token)
    assert_nil ApiToken.find(token.id).token
  end

  test "authenticate rejects unknown and blank tokens" do
    assert_equal api_tokens(:marc_iphone), ApiToken.authenticate("marc-iphone-token")
    assert_nil ApiToken.authenticate("nope")
    assert_nil ApiToken.authenticate(nil)
  end

  test "the platform is the one named, or guessed from the User-Agent" do
    assert_equal "extension", ApiToken.platform_for("extension", user_agent: "Texthyper/12 CFNetwork/1568.100.1 Darwin/24.0.0")
    assert_equal "android", ApiToken.platform_for("android", user_agent: "okhttp/5.5.1")
    assert_equal "ios", ApiToken.platform_for("", user_agent: "Texthyper/12 CFNetwork/1568.100.1 Darwin/24.0.0")
    assert_equal "ios", ApiToken.platform_for("windows-phone", user_agent: "Texthyper/12 CFNetwork/1568.100.1 Darwin/24.0.0")
    assert_equal "extension", ApiToken.platform_for("", user_agent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/141.0 Safari/537.36")
    assert_equal "api", ApiToken.platform_for("", user_agent: "curl/8.7.1")
    assert_equal "api", ApiToken.platform_for("", user_agent: nil)
  end

  test "saved_via tells apart the clients that share a token" do
    ios = api_tokens(:marc_iphone)
    assert_equal "ios", ios.saved_via(user_agent: "Texthyper/12 CFNetwork/1568.100.1 Darwin/24.0.0")
    assert_equal "ios_share", ios.saved_via(user_agent: "TexthyperShare/12 CFNetwork/1568.100.1 Darwin/24.0.0")
    assert_equal "safari_extension", ios.saved_via(user_agent: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.0 Mobile/15E148 Safari/604.1")
    assert_equal "ios", ios.saved_via(user_agent: nil)
  end

  test "saved_via names the extension's browser" do
    extension = users(:marc).api_tokens.new(device_name: "Chrome on Mac extension", platform: "extension")
    chrome = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0 Safari/537.36"
    assert_equal "chrome_extension", extension.saved_via(user_agent: chrome)
    assert_equal "edge_extension", extension.saved_via(user_agent: "#{chrome} Edg/141.0")
    assert_equal "api", extension.saved_via(user_agent: "curl/8.7.1")
    assert_equal "firefox_extension", extension.saved_via(user_agent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:144.0) Gecko/20100101 Firefox/144.0")
    assert_equal "safari_extension", extension.saved_via(user_agent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.0 Safari/605.1.15")
  end

  test "saved_via for Android, Raycast and scripts" do
    tokens = users(:marc).api_tokens
    assert_equal "android", tokens.new(device_name: "Pixel 9", platform: "android").saved_via(user_agent: "Texthyper/1.0 (Android)")
    assert_equal "raycast", tokens.new(device_name: "Raycast on marcs-mac").saved_via(user_agent: "node")
    assert_equal "api", tokens.new(device_name: "Script").saved_via(user_agent: "curl/8.7.1")
  end

  test "tokens made without a platform are plain API tokens" do
    assert users(:marc).api_tokens.create!(device_name: "Script").api?
    assert_not users(:marc).api_tokens.new(device_name: "x", platform: "blackberry").valid?
  end

  test "touch_last_used writes at most hourly" do
    token = api_tokens(:marc_iphone)
    token.touch_last_used
    first = token.reload.last_used_at
    assert_not_nil first
    token.touch_last_used
    assert_equal first, token.reload.last_used_at
  end
end
