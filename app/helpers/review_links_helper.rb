# Where to rate Texthyper in each store (User::ReviewAsk#review_stores). The
# App Store has a link that opens its write-a-review form; the others open
# the page the form is on.
module ReviewLinksHelper
  REVIEW_STORE_NAMES = {
    app_store: "App Store",
    play_store: "Google Play",
    chrome_web_store: "Chrome Web Store",
    firefox_addons: "Firefox Add-ons"
  }.freeze

  def review_store_name(store)
    REVIEW_STORE_NAMES.fetch(store)
  end

  def review_url(store)
    links = Rails.configuration.texthyper

    case store
    when :app_store then "https://apps.apple.com/app/id#{links.app_store_url[%r{/id(\d+)}, 1]}?action=write-review"
    when :play_store then links.play_store_url
    when :chrome_web_store then "#{links.chrome_web_store_url}/reviews"
    when :firefox_addons then "#{links.firefox_addon_url}reviews/"
    end
  end
end
