# A post on X, read from its page as X serves it to a visitor who isn't
# logged in. The extractors take the "Log in or sign up" panel of a short
# post's page for the article, so the post is read here instead. Readers
# mostly save a post for the page it links to: Article::Extraction turns a
# post that shares one link into that page, with the post quoted above it.
# Long posts and X's own articles are marked up differently and come back
# as nil from find, so they go through the extractor like any other page.
class Article::XPost
  HOSTS = %w[ x.com twitter.com ].freeze
  STATUS_PATH = %r{\A/\w+/status(es)?/\d+}
  PERMALINK = 'a[aria-current="page"][href*="/status/"]'
  TEXT = "div[dir=auto][lang]"
  # A post longer than this is read for itself, whatever it links to.
  MAX_WORDS_AROUND_A_LINK = 80

  def self.find(html, url)
    post = new(html, url)
    post if post.found?
  end

  def initialize(html, url)
    @url = url
    return unless self.class.status_url?(url)

    @document = Nokogiri::HTML5(html)
    # The page lists replies as posts too; the one the page is about links
    # to itself. X can send that post twice, once without its text.
    @post = @document.css("article").select { it.at_css(PERMALINK) }.find { it.at_css(TEXT) }
    @text = @post&.at_css(TEXT)
  end

  def self.status_url?(url)
    uri = URI.parse(url)
    on_x?(uri) && uri.path.to_s.match?(STATUS_PATH)
  rescue URI::Error
    false
  end

  def self.on_x?(uri)
    HOSTS.any? { uri.host.to_s == it || uri.host.to_s.end_with?(".#{it}") }
  end

  def found?
    @text.present?
  end

  def text
    @text.text.squish
  end

  # The one page the post shares, if that is what the post is for.
  def shared_url
    links = external_links
    links.first if links.one? && words_around_links <= MAX_WORDS_AROUND_A_LINK
  end

  # The post on its own: its text and pictures.
  def to_html
    "<p>#{text_html}</p>" + image_urls.map { %(<figure><img src="#{h it}" alt=""></figure>) }.join
  end

  # The post as the introduction to the page it shares.
  def quote_html
    "<blockquote><p>#{text_html}</p><footer>#{byline_html}</footer></blockquote><hr>"
  end

  private
    def handle
      @post.at_css(PERMALINK)["href"][%r{\A/(\w+)/}, 1] || URI.parse(@url).path.split("/")[1]
    end

    def name
      @post.css(%(a[href="/#{handle}"])).map { it.text.squish }.find { it.present? && !it.start_with?("@") }
    end

    def posted_on
      Time.zone.parse(@document.at_css('meta[property="article:published_time"]')&.[]("content").to_s)&.to_date
    rescue ArgumentError
      nil
    end

    def byline_html
      author = [ name, "(@#{handle})" ].compact.join(" ")
      [ %(<a href="#{h @url}">#{h author} on X</a>), posted_on&.strftime("%B %-d, %Y") ].compact.join(", ")
    end

    # X shows a shortened address and keeps the real one in the title.
    def address(link)
      title = link["title"].to_s
      title.match?(%r{\Ahttps?://}) ? title : URI.join("https://x.com/", link["href"].to_s).to_s
    rescue URI::Error
      link["href"].to_s
    end

    # Links that leave X. One without its real address is a t.co link to
    # the post's own media or one only a browser gets through, so it
    # doesn't count.
    def external_links
      @text.css("a[href]").map { address(it) }.uniq.reject { internal?(it) }
    end

    def internal?(address)
      uri = URI.parse(address)
      uri.host == "t.co" || self.class.on_x?(uri)
    rescue URI::Error
      true
    end

    def words_around_links
      copy = @text.dup
      copy.css("a").each(&:remove)
      copy.text.split.size
    end

    def image_urls
      @post.css('img[src*="pbs.twimg.com/media/"]').map { it["src"] }.uniq
    end

    def text_html(node = @text)
      node.children.map do |child|
        if child.text?
          h(child.text).gsub("\n", "<br>")
        elsif child.name == "a"
          %(<a href="#{h address(child)}">#{h child.text}</a>)
        elsif child.name == "img"
          h(child["alt"])
        else
          text_html(child)
        end
      end.join
    end

    def h(value)
      ERB::Util.html_escape(value.to_s)
    end
end
