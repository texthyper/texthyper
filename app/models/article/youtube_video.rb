# A video on YouTube. Its watch page, as YouTube serves it to the fetcher,
# is an empty shell titled " - YouTube", so the video is read from two
# other places: YouTube's oEmbed endpoint for its title, channel and
# thumbnail (no key needed), and the watch page as YouTube serves it to
# link previews, which carries the description. The description is the
# article's text, so search finds the video. The readers show the video
# above it (Article#youtube_video_id): the web plays it in place, the apps
# open it in YouTube.
#
# The iOS app (YouTubeVideo.swift) and the Android app (YouTubeVideo.kt)
# read the same video IDs from the same addresses.
class Article::YoutubeVideo
  HOSTS = %w[ youtube.com www.youtube.com m.youtube.com music.youtube.com youtube-nocookie.com www.youtube-nocookie.com ].freeze
  SHORT_HOST = "youtu.be"
  VIDEO_ID = /\A[\w-]{11}\z/
  PATH_ID = %r{\A/(?:shorts|live|embed|v)/([\w-]{11})(?:[/?]|\z)}
  OEMBED = "https://www.youtube.com/oembed"
  # The user agent YouTube serves its full watch page to. It sends Texthyper's
  # own, and every other one tried, the empty shell from a server's address.
  PAGE_USER_AGENT = "facebookexternalhit/1.1"
  TITLE_SUFFIX = " - YouTube"
  NOT_FOUND = "This video isn't on YouTube anymore, or it's private"

  attr_reader :id, :title, :channel, :thumbnail_url, :description, :published_at

  def self.id_for(url)
    uri = URI.parse(url.to_s)
    return unless uri.is_a?(URI::HTTP)

    host = uri.host.to_s.downcase
    id = if host == SHORT_HOST
      uri.path.to_s.split("/")[1]
    elsif HOSTS.include?(host)
      uri.path == "/watch" ? URI.decode_www_form(uri.query.to_s).to_h["v"] : uri.path.to_s[PATH_ID, 1]
    end
    id if id.to_s.match?(VIDEO_ID)
  rescue URI::Error, ArgumentError
    nil
  end

  def self.watch_url(id) = "https://www.youtube.com/watch?v=#{id}"
  def self.embed_url(id) = "https://www.youtube-nocookie.com/embed/#{id}"

  def initialize(id)
    @id = id
    @errors = []
  end

  def watch_url = self.class.watch_url(id)

  # The largest thumbnail first: not every video has one at full size.
  def thumbnail_urls
    [ "https://i.ytimg.com/vi/#{id}/maxresdefault.jpg", thumbnail_url ].compact.uniq
  end

  # Fills in the video from oEmbed and from the watch page, each where it
  # can: the page passed in (an app's), or else a fresh one. Raises
  # Article::Fetcher::Error when neither knows the video: NOT_FOUND when
  # YouTube said so, or else the error that got in the way, so a timeout or
  # a rate limit stays one the article can be retried for.
  def load(page_html = nil)
    read_oembed
    read_page(page_html)
    read_page(fetch_page) if description.nil?
    if title.blank?
      raise Article::Fetcher::Error, NOT_FOUND if gone? || @errors.empty?
      raise @errors.first
    end
    self
  end

  # The page fetched for the video, to keep as the article's original.
  attr_reader :fetched_page

  def content_html
    description.to_s.strip.split(/\n{2,}/).map do |paragraph|
      "<p>#{paragraph.split("\n").map { linkify(it) }.join("<br>")}</p>"
    end.join
  end

  private
    def read_oembed
      tempfile, = Article::Fetcher.download("#{OEMBED}?#{URI.encode_www_form(url: watch_url, format: "json")}", max_size: 1.megabyte)
      data = JSON.parse(tempfile.read)
      @title = data["title"].presence
      @channel = data["author_name"].presence
      @thumbnail_url = data["thumbnail_url"].presence
    rescue Article::Fetcher::Error => error
      # A private, removed or unembeddable video has no oEmbed: the page may still know it.
      @oembed_status = error.message[/\((\d{3})\)|answered (\d{3})/].to_s[/\d{3}/]
      @errors << error
    rescue JSON::ParserError
      nil
    ensure
      tempfile&.close!
    end

    def fetch_page
      @fetched_page = Article::Fetcher.fetch_page(watch_url, user_agent: PAGE_USER_AGENT).body
    rescue Article::Fetcher::Error => error
      @errors << error
      nil
    end

    # oEmbed answers 404 for a removed video and 401 or 403 for a private one.
    def gone?
      @oembed_status.in?(%w[ 401 403 404 ])
    end

    # A page an app sent may be of another video: YouTube changes videos
    # without loading a new page, so it keeps the first one's player data.
    def read_page(html)
      return if html.blank? || html[/"videoDetails":\{"videoId":"([\w-]{11})"/, 1].then { it && it != id }
      document = Nokogiri::HTML5(html)
      meta = ->(selector) { document.at_css(selector)&.[]("content").presence }

      @title ||= meta.('meta[property="og:title"]') || document.at_css("title")&.text.to_s.delete_suffix(TITLE_SUFFIX).squish.presence
      @channel ||= meta.('[itemprop="author"] link[itemprop="name"]') || json_string(html, "ownerChannelName")
      @thumbnail_url ||= meta.('meta[property="og:image"]')
      @description ||= json_string(html, "shortDescription")
      @published_at ||= meta.('meta[itemprop="datePublished"]') || meta.('meta[itemprop="uploadDate"]') || json_string(html, "publishDate")
    end

    # A string value from the player data YouTube embeds in the page.
    def json_string(html, key)
      literal = html[/"#{key}":("(?:[^"\\]|\\.)*")/, 1]
      JSON.parse(literal).presence if literal
    rescue JSON::ParserError
      nil
    end

    def linkify(line)
      line.split(%r{(https?://[^\s<>"]+)}).map.with_index do |part, index|
        index.odd? ? %(<a href="#{ERB::Util.html_escape(part)}">#{ERB::Util.html_escape(part)}</a>) : ERB::Util.html_escape(part)
      end.join
    end
end
