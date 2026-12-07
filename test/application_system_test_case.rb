require "test_helper"
require_relative "capybara_chrome_reset"
require_relative "chrome_detached_node"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # The app lives on the app subdomain; Chrome resolves *.localhost itself.
  Capybara.app_host = "http://app.localhost"
  Capybara.always_include_port = true

  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 900 ] do |options|
    options.add_argument("--disable-search-engine-choice-screen")
    # Chrome's password manager and autofill swallow keystrokes on the second sign-in of a run.
    options.add_preference(:credentials_enable_service, false)
    options.add_preference("profile.password_manager_enabled", false)
    options.add_preference("autofill.profile_enabled", false)
    options.add_preference("profile.password_manager_leak_detection", false)
  end

  # Through the real pages: the address, then a code. The email is a job the
  # app server would run on its own thread, so a fresh code replaces the
  # mailed one and is typed in here.
  def sign_in_as(user)
    visit login_path
    fill_in "email_address", with: user.email_address
    click_on "Continue"
    assert_selector "h1", text: "Check your email", wait: 10
    fill_in "code", with: LoginCode.generate_for(user)
    assert_selector "h1", text: "Home", wait: 10
  end
end
