# The phone apps. iPhone and iPad: the App Store once config/texthyper.yml has its
# listing, the TestFlight beta until then.
module IphoneAppHelper
  def iphone_app_url
    app_store_url || Rails.configuration.texthyper.testflight_url
  end

  def iphone_app_in_store?
    app_store_url.present?
  end

  def android_app_url
    Rails.configuration.texthyper.play_store_url.presence
  end

  # Safari's own "Open in the App Store" banner, which it hides when the
  # app is already installed.
  def smart_app_banner_tag
    if (app_id = app_store_url.to_s[%r{/id(\d+)}, 1])
      tag.meta(name: "apple-itunes-app", content: "app-id=#{app_id}")
    end
  end

  private
    def app_store_url
      Rails.configuration.texthyper.app_store_url.presence
    end
end
