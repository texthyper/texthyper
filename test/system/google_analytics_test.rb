require "application_system_test_case"

# The login pages and the reader share a host, so Turbo could carry gtag.js
# from one into the other, where it would report what someone reads.
class GoogleAnalyticsSystemTest < ApplicationSystemTestCase
  include GoogleAnalyticsTestHelper

  test "logging in leaves the tag behind, and logging out brings it back" do
    with_google_analytics do
      sign_in_as users(:other)
      assert_equal "undefined", evaluate_script("typeof window.gtag")

      visit root_path
      execute_script "document.querySelector(\"form[action$='/logout']\").requestSubmit()"
      assert_selector "h1", text: "Your library of good ideas.", wait: 10
      assert_equal "function", evaluate_script("typeof window.gtag")

      page.go_back
      assert_no_selector "h1", text: "Your library of good ideas.", wait: 10
      assert_equal "undefined", evaluate_script("typeof window.gtag")
    end
  end

  test "a new account gets its welcome message in the reader" do
    with_google_analytics do
      visit signup_path
      fill_in "email_address", with: "new@example.com"
      click_on "Continue"
      assert_selector "h1", text: "Check your email", wait: 10
      assert evaluate_script("window.dataLayer.some((entry) => entry[0] === 'event' && entry[1] === 'sign_up')")

      fill_in "code", with: LoginCode.generate_for(User.find_by!(email_address: "new@example.com"))
      assert_text LoginCodesController::WELCOME, wait: 10
      assert_equal "undefined", evaluate_script("typeof window.gtag")
    end
  end
end
