# A long-lived bearer token for the iOS or Android app or the browser
# extension. Only its SHA-256 digest is stored; the token itself is shown
# once, on creation.
class ApiToken < ApplicationRecord
  belongs_to :user

  enum :platform, %w[ ios android extension api ].index_by(&:itself), validate: true

  attr_reader :token

  validates :device_name, presence: true, length: { maximum: 100 }

  before_create :generate_token

  def self.authenticate(token)
    return nil if token.blank?
    find_by(token_digest: digest(token))
  end

  def self.digest(token)
    Digest::SHA256.hexdigest(token)
  end

  # What a device signing in is, from the platform it names or, for clients
  # that predate the parameter, its User-Agent: URLSession's default
  # ("Texthyper/12 CFNetwork/1568 Darwin/24.0") is the iOS app, a browser's
  # is the extension, anything else (curl, scripts) a plain API client.
  def self.platform_for(requested, user_agent:)
    if platforms.key?(requested)
      requested
    elsif user_agent.to_s.include?("CFNetwork/")
      "ios"
    elsif user_agent.to_s.start_with?("Mozilla/")
      "extension"
    else
      "api"
    end
  end

  # What a request with this token saves articles from (Article::SAVED_VIA).
  # The iOS app's token is shared with its share sheet and its Safari
  # extension, which only the User-Agent tells apart: "TexthyperShare/12
  # CFNetwork/..." and a browser's. Something shared while offline is
  # uploaded by the app, so it counts as the app.
  def saved_via(user_agent:)
    user_agent = user_agent.to_s

    if extension? || (ios? && user_agent.start_with?("Mozilla/"))
      browser = self.class.browser_for(user_agent)
      browser ? "#{browser}_extension" : "api"
    elsif ios?
      user_agent.start_with?("TexthyperShare/") ? "ios_share" : "ios"
    elsif android?
      "android"
    elsif device_name.start_with?("Raycast")
      "raycast"
    else
      "api"
    end
  end

  def self.browser_for(user_agent)
    case user_agent
    when /Firefox\// then "firefox"
    when /Edg\// then "edge"
    when /Chrome\// then "chrome"
    when /AppleWebKit\// then "safari"
    end
  end

  def touch_last_used
    update_column(:last_used_at, Time.current) if last_used_at.nil? || last_used_at < 1.hour.ago
  end

  private
    def generate_token
      @token = "th_#{SecureRandom.base58(40)}"
      self.token_digest = self.class.digest(@token)
    end
end
