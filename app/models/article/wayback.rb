# Recovers pages and images from the Wayback Machine: the capture closest
# to a given time, as the site served it. The id_ and im_ forms leave out
# the Wayback toolbar and don't rewrite links. A URL with no capture
# answers 404.
#
# The Wayback Machine firewalls an IP for an hour or more (doubling each
# time) well below its documented 480 requests a minute: production was
# blocked twice at a request a second, once with no 429 first. So requests
# are spaced 12 seconds apart (each follows a redirect, so about 10 a
# minute) within a shared budget. A 429 pauses everyone for a few minutes,
# a refused connection (the firewall) for an hour; either way Busy, or
# Blocked, is raised for the caller to try again later or give up.
module Article::Wayback
  class Busy < StandardError; end
  class Blocked < Busy; end

  REQUESTS_PER_MINUTE = 5
  PAUSE = 2.minutes
  BLOCKED_PAUSE = 1.hour
  PAUSE_KEY = "wayback/paused"
  # It takes a client that says it's Safari but isn't for an abusive bot.
  USER_AGENT = "Texthyper/1.0 (+https://texthyper.com)"

  mattr_accessor :min_interval, default: 12.seconds
  SPACING = Mutex.new
  @last_request_at = nil

  module_function

  def fetch_page(url, at:)
    request(page_url(url, at: at)) { Article::Fetcher.fetch_page(it, user_agent: USER_AGENT) }
  end

  def fetch_image(url, at:)
    request(image_url(url, at: at)) { Article::Fetcher.fetch_image(it, user_agent: USER_AGENT) }
  end

  def page_url(url, at:)
    "https://web.archive.org/web/#{timestamp(at)}id_/#{url}"
  end

  def image_url(url, at:)
    "https://web.archive.org/web/#{timestamp(at)}im_/#{url}"
  end

  def timestamp(time)
    (time || Time.current).utc.strftime("%Y%m%d%H%M%S")
  end

  def request(url)
    paused = Rails.cache.read(PAUSE_KEY)
    raise paused == "blocked" ? Blocked : Busy, "The Wayback Machine is busy" if paused || over_budget?
    space_out
    yield url
  rescue Article::Fetcher::Error => error
    raise unless error.message.match?(/answered 429|econnrefused/)
    blocked = error.message.include?("econnrefused")
    Rails.logger.warn("Wayback Machine pause: #{error.message} for #{url}")
    Rails.cache.write(PAUSE_KEY, blocked ? "blocked" : "busy", expires_in: blocked ? BLOCKED_PAUSE : PAUSE)
    raise blocked ? Blocked : Busy, "The Wayback Machine is busy"
  end

  def space_out
    SPACING.synchronize do
      wait = @last_request_at ? (@last_request_at + min_interval - Time.current).clamp(0, min_interval) : 0
      sleep(wait) if wait.positive?
      @last_request_at = Time.current
    end
  end

  def over_budget?
    count = Rails.cache.increment("wayback/requests/#{Time.current.to_i / 60}", 1, expires_in: 2.minutes)
    count.to_i > REQUESTS_PER_MINUTE
  end
end
