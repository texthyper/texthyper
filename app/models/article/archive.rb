# The permanent archive of an article: the page as it was fetched
# (gzipped), the extracted article HTML with its digest, and the images
# downloaded into Active Storage.
module Article::Archive
  extend ActiveSupport::Concern

  MAX_PASSAGE_LENGTH = 5_000

  included do
    # Dropping the stored page asks for a fresh one, not the shelf's copy.
    after_update_commit(if: -> { saved_change_to_original_html_gz? && original_html_gz.nil? }) { Shelf.forget_page(url) }

    has_one_attached :lead_image
    has_one_attached :favicon
    has_many_attached :images
  end

  # The blob id inside an archived image path in content_html
  # (/rails/active_storage/blobs/proxy/<signed id>/<filename>), read from
  # the signed id's payload: callers only look it up among the article's
  # own blobs, so the signature is not needed (and the HTML outlives
  # secret rotations).
  def self.blob_id_in(path)
    signed = path.to_s[%r{/blobs/(?:proxy|redirect)/([^/]+)/}, 1]
    return nil unless signed
    payload = JSON.parse(Base64.urlsafe_decode64(signed.split("--").first))
    payload.dig("_rails", "data")
  rescue ArgumentError, JSON::ParserError
    nil
  end

  def original_html
    original_html_gz.present? ? ActiveSupport::Gzip.decompress(original_html_gz).force_encoding(Encoding::UTF_8) : nil
  end

  def original_html=(html)
    self.original_html_gz = html.present? ? ActiveSupport::Gzip.compress(html.to_s.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)) : nil
  end

  # content_html's digest without the archived images' addresses, which
  # are new with every extraction: an article extracted twice the same way
  # keeps its digest. content_version changes either way.
  def content_digest
    Digest::SHA256.hexdigest(content_html.to_s.gsub(%r{/rails/active_storage/blobs/[^"\s]+}, ""))
  end

  def set_content(html)
    self.content_html = html
    self.content_version = html.present? ? Digest::SHA256.hexdigest(html) : nil
    self.content_text = html.present? ? Article::Sanitizer.text_of(html) : nil
    self.word_count = content_text.to_s.split.size
  end

  # The text reader/reader.js anchors highlights in: textContent with runs
  # of whitespace collapsed and the ends trimmed. Positions into it are the
  # same here, on the web and on iOS.
  def normalized_text
    Nokogiri::HTML5.fragment(content_html.to_s).text.gsub(/\s+/, " ").strip
  end

  def content_markdown
    Article::Sanitizer.markdown_of(content_html)
  end

  # Selectors for a passage quoted from the article (an imported highlight,
  # a Kindle clipping), or nil when the passage is not in the text or too
  # long to search for: the time grows with the length of both.
  def locate(passage)
    return nil if passage.to_s.length > MAX_PASSAGE_LENGTH
    text = normalized_text
    needle = passage.to_s.gsub(/\s+/, " ").strip
    return nil if needle.blank? || text.blank?
    start = text.index(needle) || text.downcase.index(needle.downcase) || text.index(loose_pattern(needle))
    return nil unless start
    finish = (text.match(loose_pattern(needle), start)&.end(0)) || start + needle.length
    {
      quote: { "exact" => text[start...finish], "prefix" => text[[ start - 32, 0 ].max...start], "suffix" => text[finish, 32].to_s },
      position: { "start" => start, "end" => finish }
    }
  rescue Regexp::TimeoutError
    nil
  end

  # content_html with the archived image paths made absolute, for API
  # clients that download them for offline reading.
  def content_html_for(host)
    return content_html if content_html.blank? || host.blank?
    content_html.gsub(/(src|href)="\/rails\//, "\\1=\"#{host.chomp("/")}/rails/")
  end

  # Only for a lead image the analyzer could read: the content type comes
  # from the publisher's server, so a "PNG" can be empty or an HTML page,
  # and libvips raises on every request for its variant.
  def thumbnail
    return nil unless lead_image.attached? && lead_image.variable? && lead_image.metadata["width"]
    lead_image.variant(resize_to_fill: [ 160, 160 ], format: :webp, saver: { quality: 80 })
  end

  def favicon_url_for(host)
    return nil unless favicon.attached?
    blob = favicon.blob
    "#{host.to_s.chomp("/")}#{Rails.application.routes.url_helpers.rails_service_blob_proxy_path(blob.signed_id, blob.filename)}"
  end

  # The archived lead image when there is one, else the publisher's URL.
  def lead_image_url_for(host)
    return lead_image_url unless host.present? && lead_image.attached?
    blob = lead_image.blob
    "#{host.chomp("/")}#{Rails.application.routes.url_helpers.rails_service_blob_proxy_path(blob.signed_id, blob.filename)}"
  end

  private
    # Kindle and other apps normalise quotes and dashes; match those loosely.
    def loose_pattern(needle)
      pieces = needle.split(/(["'“”‘’\-–—…]|\s+)/).reject(&:empty?).map do |piece|
        case piece
        when /\A\s+\z/ then '\s+'
        when /\A["“”]\z/ then '["“”]'
        when /\A['‘’]\z/ then "['‘’]"
        when /\A[\-–—]\z/ then '[\-–—]'
        when "…" then '(?:…|\.\.\.)'
        else Regexp.escape(piece)
        end
      end
      Regexp.new(pieces.join, Regexp::IGNORECASE)
    end
end
