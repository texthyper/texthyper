require "test_helper"
require "verify_human/test_helpers"

# GA4 (shared/google_analytics): on the marketing and login pages, never on
# the reader or a page with a token in its address.
class GoogleAnalyticsTest < ActionDispatch::IntegrationTest
  include GoogleAnalyticsTestHelper
  include HumanVerification::TestHelpers

  setup { @user = users(:marc) }

  test "without a measurement id there is no gtag.js, but pages can still send events" do
    host! "localhost"
    get landing_path

    assert_response :success
    assert_untagged
    assert_match "function gtag(){dataLayer.push(arguments);}", response.body
  end

  test "the marketing pages load gtag.js from the first-party path and send page views back through it" do
    host! "localhost"

    with_google_analytics do
      [ "/", "/privacy", "/terms", "/mcp", "/help", "/docs/api", "/alternatives", "/alternatives/#{Alternative.all.first.to_param}" ].each do |path|
        get path
        assert_response :success, path
        assert_tagged
        assert_match "transport_url: 'https://localhost/metrics'", response.body
      end

      get "/no-such-page"
      assert_response :not_found
      assert_tagged
    end
  end

  test "only analytics is granted: the ad consents stay denied" do
    host! "localhost"
    with_google_analytics { get landing_path }

    defaults, update = response.body.scan(/gtag\('consent', '(?:default|update)', \{(.*?)\}\)/m).map { |(settings)| settings.scan(/'(\w+)': '(\w+)'/).to_h }
    assert_equal({ "ad_storage" => "denied", "ad_user_data" => "denied", "ad_personalization" => "denied", "analytics_storage" => "denied" }, defaults)
    assert_equal({ "analytics_storage" => "granted" }, update)
  end

  test "the login and code pages have the tag" do
    with_google_analytics do
      [ login_path, signup_path ].each do |path|
        get path
        assert_response :success
        assert_tagged
      end

      post login_path, params: { email_address: @user.email_address }
      follow_redirect!
      assert_tagged
    end
  end

  test "the login page has no tag with an email address in its address" do
    with_google_analytics { get login_path(email: "marc@example.com") }

    assert_response :success
    assert_untagged
  end

  test "the login page has no tag when it shows a message, which a full page load would lose" do
    with_google_analytics do
      get login_link_path(sid: "nope")
      follow_redirect!
    end

    assert_select "#alert", /invalid or has expired/
    assert_untagged
  end

  test "the login link has no tag: its address logs you in" do
    with_google_analytics { get login_link_path(sid: @user.generate_token_for(:sign_in)) }

    assert_response :success
    assert_untagged
  end

  test "the human check has no tag, as the login link shows it too" do
    with_google_analytics do
      with_human_verification_configured do
        patch login_link_path(sid: @user.generate_token_for(:sign_in))
      end
    end

    assert_select "h1", "One quick check"
    assert_untagged
  end

  test "the unsubscribe page has no tag: its address has a token" do
    with_google_analytics do
      get onboarding_unsubscription_path(token: @user.generate_token_for(:onboarding_unsubscribe))
      assert_response :success
      assert_untagged

      post onboarding_unsubscription_path(token: @user.generate_token_for(:onboarding_unsubscribe))
      assert_response :success
      assert_untagged
    end
  end

  test "the OAuth consent and error pages have no tag: their addresses have the client's parameters" do
    sign_in_as @user
    application = Doorkeeper::Application.create!(name: "Claude", redirect_uri: "https://claude.ai/api/mcp/auth_callback", scopes: "mcp", confidential: false)
    consent = { client_id: application.uid, redirect_uri: application.redirect_uri, response_type: "code", state: "xyz", scope: "mcp",
      code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest("verifier"), padding: false), code_challenge_method: "S256" }

    with_google_analytics do
      get oauth_authorization_path(consent)
      assert_response :success
      assert_untagged

      get oauth_authorization_path(consent.except(:code_challenge))
      assert_response :bad_request
      assert_untagged
    end
  end

  test "the reader never has the tag" do
    sign_in_as @user

    with_google_analytics do
      [ root_path, liked_path, archive_path, notes_path, search_path(q: "a"), article_path(@user.articles.first),
        settings_account_path, settings_library_path ].each do |path|
        get path
        assert_response :success, path
        assert_untagged
      end
    end
  end

  test "a new account sends sign_up once, on the code page" do
    with_google_analytics do
      post login_path, params: { email_address: "new@example.com" }
      follow_redirect!
      assert_match 'gtag("event", "sign_up", { method: "email" });', response.body
      assert_no_match(/gtag\([^)]*new@example\.com/, response.body)

      get new_login_code_path
      assert_no_match "sign_up", response.body
    end
  end

  test "logging in to an account that exists sends no sign_up" do
    with_google_analytics do
      post login_path, params: { email_address: @user.email_address }
      follow_redirect!
    end

    assert_no_match "sign_up", response.body
  end

  private
    def assert_tagged
      assert_select "head script[async][data-turbo-track=reload][src=?]", "https://#{host}/metrics/gtag/js?id=G-TEST"
    end

    def assert_untagged
      assert_no_match "/gtag/js", response.body
      assert_no_match "G-TEST", response.body
    end
end
