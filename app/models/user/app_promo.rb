# The app card in the sidebar: shown until the account signs in on the iOS or
# Android app or dismisses it.
module User::AppPromo
  extend ActiveSupport::Concern

  def native_app?
    api_tokens.where(platform: %w[ ios android ]).exists?
  end

  def app_promo?
    app_promo_dismissed_at.nil? && !native_app?
  end

  def dismiss_app_promo
    touch(:app_promo_dismissed_at)
  end
end
