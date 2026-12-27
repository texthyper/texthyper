module GoogleAnalyticsTestHelper
  def with_google_analytics(&)
    credentials = Rails.application.credentials
    dig = credentials.method(:dig)
    google_analytics = { measurement_id: "G-TEST" }

    credentials.stub(:dig, ->(*keys) { keys.first == :google_analytics ? google_analytics.dig(*keys.drop(1)) : dig.call(*keys) }, &)
  end
end
