# The browser and its extension's store link, for the first-run cards on
# Home (articles/_setup).
module SetupHelper
  BROWSER_NAMES = { "chrome" => "Chrome", "edge" => "Edge", "firefox" => "Firefox", "safari" => "Safari" }.freeze

  # Edge, Brave, Arc and Opera all claim to be Chrome too, so the order
  # matters; the Chromium ones without their own store use Chrome's.
  def detected_browser(user_agent = request.user_agent.to_s)
    case user_agent
    when /Firefox\// then "firefox"
    when /Edg\// then "edge"
    when /Chrome\// then "chrome"
    when /Safari\// then "safari"
    end
  end

  # Phones and tablets save through the app's share sheet instead.
  def mobile_browser?(user_agent = request.user_agent.to_s)
    user_agent.match?(/iPhone|iPad|iPod|Android/)
  end

  # The steps Home offers on this device.
  def setup_steps(user)
    mobile_browser? ? user.pending_setup_steps.without("extension") : user.pending_setup_steps
  end

  # The way to save from this device, which Home leads with.
  def lead_setup_step
    mobile_browser? ? "app" : "extension"
  end

  def android?(user_agent = request.user_agent.to_s)
    user_agent.include?("Android")
  end

  def extension_store_url(browser)
    links = Rails.configuration.texthyper
    case browser
    when "chrome" then links.chrome_web_store_url
    when "edge" then links.edge_addon_url || links.chrome_web_store_url
    when "firefox" then links.firefox_addon_url
    when "safari" then links.safari_extension_url
    end
  end
end
