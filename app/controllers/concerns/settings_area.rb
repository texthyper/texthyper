# Included by every controller that renders a page under /settings, where
# the sidebar becomes the settings sidebar (settings/_nav). Remembers the
# app page you came from, so "Back to app" returns there rather than to the
# last settings page you looked at.
module SettingsArea
  extend ActiveSupport::Concern

  AREA = "/settings"
  LOCATION_LIMIT = 2.kilobytes

  included do
    before_action :remember_app_location
    helper_method :app_location
  end

  private
    def remember_app_location
      referer = URI.parse(request.referer.to_s)
      return unless referer.host == request.host && !referer.path.start_with?(AREA)
      return if referer.request_uri.bytesize > LOCATION_LIMIT

      session[:app_location] = referer.request_uri
    rescue URI::InvalidURIError
    end

    def app_location
      session[:app_location] || root_path
    end
end
