class Article < ApplicationRecord
  include Revisioned, Archive, Progress, Searchable

  STATUSES = %w[pending ready failed].freeze
  SAVED_VIA = %w[
    web bookmarklet ios ios_share android
    safari_extension chrome_extension firefox_extension edge_extension
    raycast mcp import api starter shelf
  ].freeze
  SORTS = %w[newest oldest longest].freeze
  WORDS_PER_MINUTE = 250

  # Plain words for a failure, matched against the fetcher's messages, which
  # are all that's stored.
  FAILURE_REASONS = {
    gone: [ "Page no longer exists", /\(404\)|answered 410/ ],
    blocked: [ "Site blocked us", /answered (401|403|429)/ ],
    unreachable: [ "Site unreachable", /Could not reach the site \((?!not a)|took too long|answered 5\d\d/ ]
  }.freeze

  belongs_to :user
  belongs_to :folder, optional: true
  has_many :highlights, dependent: :destroy
  has_many :taggings, dependent: :destroy
  has_many :tags, -> { order(Arel.sql("lower(tags.name)")) }, through: :taggings
  has_many :reports, dependent: :delete_all
  has_many :repairs, dependent: :delete_all

  normalizes :url, with: ->(url) { Article.normalize_url(url) }

  validates :url, presence: true, length: { maximum: 2048 }, uniqueness: { scope: :user_id, message: "is already saved" }
  validate :url_is_a_web_address
  validates :title, length: { maximum: 500 }
  validates :status, inclusion: { in: STATUSES }
  validates :saved_via, inclusion: { in: SAVED_VIA }, allow_nil: true, on: :create
  validate :folder_belongs_to_user

  before_validation :set_defaults, on: :create

  # Not the ones every account starts with (User::StarterArticles). Articles
  # from before saved_via was recorded have none.
  scope :saved_by_reader, -> { where("articles.saved_via IS DISTINCT FROM 'starter'") }
  scope :unread, -> { where(archived: false) }
  scope :liked, -> { where(liked: true) }
  scope :archived, -> { where(archived: true) }
  scope :failed, -> { where(status: "failed") }
  scope :in_state, ->(state) {
    case state.to_s
    when "liked" then liked
    when "archived" then archived
    when "all" then all
    else unread
    end
  }
  scope :in_folder, ->(folder) { where(folder: folder) }
  scope :tagged, ->(name) { joins(:tags).where("lower(tags.name) = ?", name.to_s.downcase) }
  scope :with_list_includes, -> { includes(:tags, :folder, lead_image_attachment: :blob, favicon_attachment: :blob) }
  scope :sorted, ->(sort) {
    case sort.to_s
    when "oldest" then order(saved_at: :asc, id: :asc)
    when "longest" then order(word_count: :desc, saved_at: :desc, id: :desc)
    else order(saved_at: :desc, id: :desc)
    end
  }

  # Saves a URL for a user, or returns the article already saved for it.
  # html is the page as the client rendered it (extension, share sheet),
  # which gets paywalled and logged-in pages right, and is the way out for
  # an article that failed because the site blocks the fetcher. via is one
  # of SAVED_VIA and says where the article was first saved from: saving it
  # again from elsewhere doesn't change it, except for a starter article.
  # pace is extract_later's: :bulk for many at once.
  def self.save_url(user, url:, via: nil, via_app: nil, html: nil, title: nil, folder: nil, tags: nil, pace: :save)
    normalized = normalize_url(url)
    article = user.articles.find_by(url: normalized)
    if article
      article.update(saved_via: via, saved_via_app: via_app) if article.starter?
      article.update(folder: folder) if folder
      article.tag_names = tags if tags
      if html.present? && !article.ready?
        article.extract_from(html)
      elsif article.pending?
        article.extract_later(pace:)
      end
      return article
    end

    article = user.articles.new(url: normalized, title: title.to_s, folder: folder, saved_via: via, saved_via_app: via_app)
    article.original_html = html if html.present?
    article.original_source = html.present? ? "client" : "fetched"
    if article.save
      article.tag_names = tags if tags
      article.extract_later(pace:)
    end
    article
  end

  def self.normalize_url(original)
    url = original.to_s.strip
    return url if url.blank?
    url = "https://#{url}" unless url.match?(%r{\A[a-z][a-z0-9+.-]*://}i)
    uri = URI.parse(url)
    return original.to_s.strip unless uri.is_a?(URI::HTTP)
    uri.host = uri.host&.downcase
    uri.fragment = nil
    uri.path = "/" if uri.path.blank?
    if uri.query.present?
      kept = URI.decode_www_form(uri.query).reject { |key, _| key.match?(/\A(utm_|fbclid|gclid|mc_cid|mc_eid|ref\z)/i) }
      uri.query = kept.empty? ? nil : URI.encode_www_form(kept)
    end
    uri.to_s
  rescue URI::InvalidURIError
    original.to_s.strip
  end

  # pace is the account's turn it takes (User::ExtractionPacing); wait is
  # the least it waits. A save runs ahead of imports and bulk retries
  # (ApplicationJob's priority): the queue runs the oldest due job first, so
  # at the same priority one account's import holds up everyone's saves.
  def extract_later(pace: :save, wait: 0.seconds)
    wait = [ user.reserve_extraction(pace), wait ].max
    ArticleExtractionJob.set(wait: (wait if wait.positive?), priority: (5 if pace == :save)).perform_later(self)
  end

  def retry_extraction(pace: :save, wait: 0.seconds)
    update!(status: "pending", error_message: nil)
    extract_later(pace: pace, wait: wait)
  end

  # Tries a failed article again with the client's page. One still waiting
  # takes a new save's turn, which comes before an import's; the job it was
  # waiting for then finds it done.
  def extract_from(html)
    self.original_html = html
    self.original_source = "client"
    retry_extraction
  end

  def starter? = saved_via == "starter"
  def pending? = status == "pending"
  def ready? = status == "ready"
  def failed? = status == "failed"

  def self.failure_kind_for(message)
    FAILURE_REASONS.find { |_, (_, pattern)| message.to_s.match?(pattern) }&.first
  end

  def failure_reason
    FAILURE_REASONS.dig(Article.failure_kind_for(error_message), 0) || "Couldn't save"
  end

  def blocked?
    failed? && Article.failure_kind_for(error_message) == :blocked
  end

  # A failure the Wayback Machine might fix, if it hasn't answered already.
  def wayback_worth_trying?
    failed? && Article.failure_kind_for(error_message).present? && !error_message.include?("Wayback Machine")
  end

  def reading_time
    [ (word_count / WORDS_PER_MINUTE.to_f).ceil, 1 ].max
  end

  def youtube_video_id
    Article::YoutubeVideo.id_for(url)
  end

  def display_title
    title.presence || domain.presence || url
  end

  def like
    update!(liked: true, liked_at: Time.current) unless liked?
  end

  def unlike
    update!(liked: false, liked_at: nil) if liked?
  end

  def archive
    update!(archived: true, archived_at: Time.current) unless archived?
  end

  def unarchive
    update!(archived: false, archived_at: nil) if archived?
  end

  def tag_names
    tags.map(&:name)
  end

  def tag_names=(names)
    names = Array(names).flat_map { |name| name.to_s.split(",") }.map { |name| name.strip.squish.delete_prefix("#") }.reject(&:blank?).uniq(&:downcase)
    wanted = names.map { |name| Tag.named(user, name) }.compact
    transaction do
      taggings.where.not(tag_id: wanted.map(&:id)).destroy_all
      (wanted - tags.reload).each { |tag| taggings.create!(tag: tag) }
      touch_revision if persisted?
    end
    tags.reset
  end

  # Metadata for lists and sync; pass content: true (and host:, so archived
  # image URLs are absolute) for the full article.
  def as_json(options = {})
    json = {
      id:, url:, title:, author:, site_name:, domain:, excerpt:, word_count:, reading_time:,
      lead_image_url: lead_image_url_for(options[:host]), favicon_url: favicon_url_for(options[:host]),
      status:, error_message:, failure_reason: (failure_reason if failed?), liked:, liked_at:, archived:, archived_at:, folder_id:,
      tags: tag_names, starter: starter?, highlights_count:, progress:, saved_at:, published_at:,
      revision:, created_at:, updated_at:
    }
    if options[:content]
      json[:content_html] = content_html_for(options[:host])
      json[:content_version] = content_version
    end
    json
  end

  # The article's highlights and notes as Markdown, for pasting into a
  # notes app (also what highlights.md in an export is made of).
  def highlights_markdown(highlights = self.highlights.order(:created_at))
    lines = [ "## #{display_title}", "", "#{[ author, domain ].compact_blank.join(" · ")} · #{url}", "" ]
    highlights.each do |highlight|
      lines << "> #{highlight.text}"
      lines << "" << highlight.comment.gsub(/^/, "    ") if highlight.comment.present?
      lines << ""
    end
    lines.join("\n")
  end

  def add_tag(name)
    tag = Tag.named(user, name)
    return nil unless tag
    taggings.find_or_create_by!(tag: tag)
    touch_revision
    tags.reset
    tag
  end

  def remove_tag(tag)
    taggings.where(tag: tag).destroy_all
    touch_revision
    tags.reset
  end

  private
    def set_defaults
      self.saved_at ||= Time.current
      self.domain = URI.parse(url).host.to_s.delete_prefix("www.") if url.present? && domain.blank?
    rescue URI::InvalidURIError
      nil
    end

    def url_is_a_web_address
      return if url.blank?
      uri = URI.parse(url)
      valid = uri.is_a?(URI::HTTP) && uri.host.present? && (uri.host.include?(".") || uri.host == "localhost")
      errors.add(:url, "must be a web address") unless valid
    rescue URI::InvalidURIError
      errors.add(:url, "must be a web address")
    end

    def folder_belongs_to_user
      errors.add(:folder, "must be yours") if folder && folder.user_id != user_id
    end
end
