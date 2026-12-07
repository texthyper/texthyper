require "test_helper"

# The "Get the iPhone app" card in the sidebar, the Smart App Banner, and
# the App Store link replacing TestFlight once config/texthyper.yml has it.
class AppPromoTest < ActionDispatch::IntegrationTest
  APP_STORE_URL = "https://apps.apple.com/app/texthyper/id6827296855"

  # Home has its own app card among the setup cards (articles/_setup), so
  # the sidebar's is looked for on another list.
  test "the card shows for accounts without the iOS app, linking to TestFlight before the App Store listing" do
    with_app_store_url nil do
      sign_in_as users(:other)
      get liked_path
      assert_select "#app_promo", text: /Get the iPhone app/
      assert_select "#app_promo a[href=?]", Rails.configuration.texthyper.testflight_url, text: /TestFlight/
    end
  end

  test "the card stays away from accounts that have the iOS app" do
    sign_in_as users(:marc)
    get root_path
    assert_select "#app_promo", count: 0
  end

  test "dismissing the card removes it for good" do
    sign_in_as users(:other)
    post app_promo_dismissal_path, as: :turbo_stream
    assert_response :success
    assert_match(/turbo-stream action="remove" target="app_promo"/, response.body)

    get root_path
    assert_select "#app_promo", count: 0
  end

  test "dismissing without Turbo goes back where it was" do
    sign_in_as users(:other)
    post app_promo_dismissal_path, headers: { "Referer" => liked_url }
    assert_redirected_to liked_url
    assert users(:other).reload.app_promo_dismissed_at
  end

  test "no Smart App Banner before the App Store listing" do
    with_app_store_url nil do
      sign_in_as users(:other)
      get root_path
      assert_select "meta[name=apple-itunes-app]", count: 0
    end
  end

  test "the App Store listing brings the banner on the app host and replaces TestFlight everywhere" do
    with_app_store_url APP_STORE_URL do
      sign_in_as users(:other)
      get liked_path
      assert_select "meta[name=apple-itunes-app][content=?]", "app-id=6827296855"
      assert_select "#app_promo a[href=?]", APP_STORE_URL, text: /App Store/

      sign_out
      get login_path
      assert_select "meta[name=apple-itunes-app][content=?]", "app-id=6827296855"

      host! "localhost"
      get "/"
      assert_select "a[href=?]", APP_STORE_URL, count: 3
      assert_select "a[href*=testflight]", count: 0
    end
  end

  private
    def with_app_store_url(url)
      previous = Rails.configuration.texthyper.app_store_url
      Rails.configuration.texthyper.app_store_url = url
      yield
    ensure
      Rails.configuration.texthyper.app_store_url = previous
    end
end
