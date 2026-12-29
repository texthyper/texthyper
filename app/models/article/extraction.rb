# The whole pipeline for one article: fetch (unless the client sent the
# page), archive the original, extract, sanitize, archive the images, and
# store the result. A post on X that shares a link becomes the page it
# links to, with the post quoted above it. A page that's gone, blocked or
# unreachable comes from the Wayback Machine instead, with its lead image.
# wayback_only: skips the live fetch for an article whose live fetch already
# failed. Failures leave the article listed as failed with its URL and the
# reason. A Google Doc is read from its plain view (Article::GoogleDoc), a
# YouTube video from YouTube (Article::YoutubeVideo).
class Article::Extraction
  MAX_IMAGES = 20
  # Every Wayback request counts against its tight limits, so a page from it
  # brings its lead image and nothing more.
  MAX_WAYBACK_IMAGES = 0

  # The reader deleted the article while its extraction was running.
  class Deleted < StandardError; end

  attr_reader :article, :extractor

  def initialize(article, extractor: Article::Extractor, wayback_only: false)
    @article = article
    @extractor = extractor
    @wayback_only = wayback_only
  end

  def run
    if (content = User::StarterArticles.content_for(article))
      article.set_content(content)
      article.update!(status: "ready", error_message: nil)
    elsif (video_id = Article::YoutubeVideo.id_for(article.url))
      store_video(video_id)
    else
      store_page
    end
    article
  rescue Deleted
    article
  rescue Article::Fetcher::Error, Article::Extractor::Error => e
    fail_with(e.message)
  rescue Article::Wayback::Busy
    raise
  rescue => e
    Rails.error.report(e, context: { article_id: article.id, url: article.url })
    fail_with("Something went wrong while extracting: #{e.message}")
  end

  private
    def store_page
      html = stored_page || fetch
      post = Article::XPost.find(html, article.url)
      result = extract_page(html, post)
      content = Article::Sanitizer.sanitize(result["content_html"], base_url: article.url)
      titles = [ google_doc? ? Article::GoogleDoc.title(article.title) : article.title, result["title"] ]
      if post
        if (shared = extract_shared(post))
          result, content = shared
          titles = [ result["title"], article.title ]
        else
          content = Article::Sanitizer.sanitize(post.to_html, base_url: article.url)
          result = result.merge("excerpt" => post.text)
        end
      end
      content = archive_images(content)
      archive_lead_image(result["lead_image_url"])
      archive_favicon(result["favicon_url"])

      article.set_content(content)
      article.update!(
        title: titles.map { it.to_s.squish.truncate(500) }.find(&:present?) || article.domain.to_s,
        author: result["author"].to_s.squish.truncate(255).presence,
        site_name: result["site_name"].to_s.squish.truncate(255).presence || article.domain,
        published_at: parse_time(result["published_at"]),
        excerpt: result["excerpt"].to_s.squish.truncate(600).presence || article.content_text.to_s.truncate(400),
        lead_image_url: result["lead_image_url"].to_s.truncate(2048).presence,
        status: "ready",
        error_message: nil
      )
    end

    # A video's own text is its description; the readers show the video
    # above it, its thumbnail as the lead image.
    def store_video(video_id)
      @video = true
      video = Article::YoutubeVideo.new(video_id).load(article.original_html)
      if video.fetched_page && article.original_source != "client"
        article.original_html = video.fetched_page
        article.original_source = "fetched"
        article.save!
      end
      content = Article::Sanitizer.sanitize(video.content_html, base_url: video.watch_url)
      thumbnail_url = archive_thumbnail(video)

      article.set_content(content)
      article.update!(
        title: video.title.squish.truncate(500),
        author: video.channel.to_s.squish.truncate(255).presence,
        site_name: "YouTube",
        published_at: parse_time(video.published_at),
        excerpt: article.content_text.to_s.squish.truncate(600).presence,
        lead_image_url: thumbnail_url,
        status: "ready",
        error_message: nil
      )
    end

    # An earlier extraction of the video's empty page may have left
    # YouTube's logo as the lead image.
    def archive_thumbnail(video)
      return article.lead_image_url if article.lead_image.attached? && video.thumbnail_urls.include?(article.lead_image_url)
      article.lead_image.purge if article.lead_image.attached?
      video.thumbnail_urls.find { archive_lead_image(it) }
    end

    # A Google Doc's editor page has none of its text: fetch the Doc instead.
    def stored_page
      html = article.original_html.presence
      html unless google_doc? && Article::GoogleDoc.editor_page?(html)
    end

    def google_doc?
      Article::GoogleDoc.document?(article.url)
    end

    def fetch
      page, source = fetch_live_or_archived
      article.original_html = page.body
      article.original_source = source
      article.save!
      page.body
    end

    # The Wayback Machine keeps a Google Doc's editor page, which has none
    # of its text, so a Doc is only ever fetched live.
    def fetch_live_or_archived
      if google_doc?
        [ Article::GoogleDoc.fetch_page(article.url), "fetched" ]
      elsif @wayback_only
        fetch_from_wayback(Article::Fetcher::Error.new(article.error_message))
      else
        fetch_live
      end
    end

    def fetch_live
      [ Stack.cache_page(article.url) { Article::Fetcher.fetch_page(article.url) }, "fetched" ]
    rescue Article::Fetcher::Error => error
      raise unless Article.failure_kind_for(error.message)
      fetch_from_wayback(error)
    end

    def fetch_from_wayback(live_error)
      [ Article::Wayback.fetch_page(article.url, at: article.saved_at), "wayback" ]
    rescue Article::Fetcher::Error => wayback_error
      raise live_error unless Article.failure_kind_for(wayback_error.message) == :gone
      raise Article::Fetcher::Error, "#{live_error.message}, and the Wayback Machine has no copy"
    rescue Article::Wayback::Busy => busy
      raise busy.class, live_error.message
    end

    # A post's page is only read for its title, author and date, so one the
    # extractor can't read still saves.
    def extract_page(html, post)
      extractor.call(html, article.url)
    rescue Article::Extractor::Error
      raise unless post
      {}
    end

    # The page a post on X shares, as the article: its extraction, with the
    # post quoted above its content. It is fetched again on every
    # extraction; when it can't be had, the post is the article.
    def extract_shared(post)
      return if from_wayback? || !(url = post.shared_url)
      result = extractor.call(Article::Fetcher.fetch_page(url).body, url)
      result["lead_image_url"] = Article::Sanitizer.absolutize(result["lead_image_url"], URI.parse(url)) if result["lead_image_url"].present?
      quote = Article::Sanitizer.sanitize(post.quote_html, base_url: article.url)
      [ result, quote + Article::Sanitizer.sanitize(result["content_html"], base_url: url) ]
    rescue Article::Fetcher::Error, Article::Extractor::Error, URI::Error
      nil
    end

    def from_wayback?
      article.original_source == "wayback"
    end

    # A video's thumbnail is always on YouTube, whatever its page came from.
    def fetch_image(url)
      if from_wayback? && !@video
        Article::Wayback.fetch_image(url, at: article.saved_at)
      else
        Article::Fetcher.fetch_image(url)
      end
    rescue Article::Wayback::Busy => e
      raise Article::Fetcher::Error, e.message
    end

    # Attaching to a deleted article records the image but never writes its
    # file: Active Storage uploads after an update commits, and this one
    # updates no row. The lock waits for a delete that hasn't committed yet
    # (an account's is one long transaction) and holds off a new one.
    def store_unless_deleted
      Article.transaction do
        raise Deleted unless Article.lock.where(id: article.id).pick(:id)
        yield
      end
    end

    def archive_images(content)
      fragment = Nokogiri::HTML5.fragment(content)
      blobs = {}
      fragment.css("img[src]").first(from_wayback? ? MAX_WAYBACK_IMAGES : MAX_IMAGES).each do |img|
        blob = blobs[img["src"]] ||= archive_image(img["src"])
        next unless blob
        if icon_sized?(blob) && img.ancestors("figure").empty?
          img.remove
        else
          img["src"] = proxy_path(blob)
        end
      end
      fragment.css("p, div").each { |node| node.remove if node.children.empty? }
      fragment.to_html
    end

    def archive_image(url)
      return nil unless url.to_s.match?(%r{\Ahttps?://})
      tempfile, content_type = fetch_image(url)
      store_unless_deleted do
        blob = ActiveStorage::Blob.create_and_upload!(io: tempfile, filename: filename_for(url, "image"), content_type: content_type)
        blob.analyze unless blob.analyzed?
        article.images.attach(blob)
        blob
      end
    rescue Article::Fetcher::Error, URI::Error
      nil
    ensure
      tempfile&.close!
    end

    def archive_lead_image(url)
      return if url.blank? || article.lead_image.attached?
      url = Article::Sanitizer.absolutize(url, URI.parse(article.url))
      tempfile, content_type = fetch_image(url)
      store_unless_deleted do
        article.lead_image.attach(io: tempfile, filename: filename_for(url, "lead"), content_type: content_type)
      end
    rescue Article::Fetcher::Error, URI::Error
      nil
    ensure
      tempfile&.close!
    end

    ICON_MAX_PIXELS = 100

    def icon_sized?(blob)
      width, height = blob.metadata.values_at("width", "height")
      return false if width.nil? || height.nil? || blob.content_type == "image/svg+xml"
      [ width, height ].max <= ICON_MAX_PIXELS
    end

    def archive_favicon(url)
      return if url.blank? || article.favicon.attached? || from_wayback?
      tempfile, content_type = fetch_image(url)
      store_unless_deleted do
        article.favicon.attach(io: tempfile, filename: filename_for(url, "favicon"), content_type: content_type)
      end
    rescue Article::Fetcher::Error, URI::Error
      nil
    ensure
      tempfile&.close!
    end

    def filename_for(url, fallback)
      name = File.basename(URI.parse(url).path.to_s).truncate(100, omission: "")
      name.blank? || name == "/" ? fallback : name
    rescue URI::Error
      fallback
    end

    def proxy_path(blob)
      Rails.application.routes.url_helpers.rails_service_blob_proxy_path(blob.signed_id, blob.filename)
    end

    def parse_time(value)
      return nil if value.blank?
      Time.zone.parse(value.to_s) || DateTime.parse(value.to_s).to_time
    rescue ArgumentError, TypeError
      nil
    end

    def fail_with(message)
      article.restore_attributes
      article.update!(status: "failed", error_message: message.to_s.truncate(255))
      article
    end
end
