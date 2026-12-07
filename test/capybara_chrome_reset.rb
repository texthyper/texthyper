# Chrome 158 rejects the "*" origin Capybara 3.40 passes to Storage.clearDataForOrigin
# in reset!, failing every system test in teardown. Mirrors the fallback in
# teamcapybara/capybara#2868; delete once a Capybara release includes it.
require "capybara/selenium/driver"
require "capybara/selenium/driver_specializations/chrome_driver"

module CapybaraChromeReset
  def reset!
    @origin_before_reset = begin
      uri = URI.parse(current_url)
      "#{uri.scheme}://#{uri.host}:#{uri.port}" if uri.scheme&.start_with?("http")
    rescue
      nil
    end
    super
  end

  def execute_cdp(cmd, params = {})
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    raise unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
    super("Storage.clearDataForOrigin", { origin: @origin_before_reset, storageTypes: "local_storage" }) if @origin_before_reset
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(CapybaraChromeReset)
