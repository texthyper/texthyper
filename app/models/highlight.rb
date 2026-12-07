# A highlighted passage, anchored by the selectors reader/reader.js
# produces (quote with context, position in the normalized text, and the
# content_version of the HTML it was made on), with an optional comment.
class Highlight < ApplicationRecord
  include Revisioned

  COLORS = %w[yellow green blue pink purple].freeze

  belongs_to :user
  belongs_to :article, counter_cache: true

  validates :color, inclusion: { in: COLORS }
  validates :comment, length: { maximum: 10_000 }
  validate :quote_or_position_present

  before_validation { self.user ||= article&.user }
  before_validation :normalize_selectors
  after_commit :touch_article, on: %i[ create update destroy ]

  scope :recent, -> { order(created_at: :desc) }
  scope :commented, -> { where.not(comment: [ nil, "" ]) }

  def text
    quote["exact"].to_s
  end

  # Selectors always carry every key: an imported highlight that couldn't be
  # located has only an exact quote, and the iOS app requires the rest.
  def as_json(*)
    {
      id:, article_id:,
      quote: { "exact" => "", "prefix" => "", "suffix" => "" }.merge(quote.to_h),
      position: { "start" => 0, "end" => 0 }.merge(position.to_h),
      content_version:, color:, comment:, revision:, created_at:, updated_at:
    }
  end

  private
    def quote_or_position_present
      errors.add(:quote, "or position is required") if text.blank? && position.blank?
    end

    def normalize_selectors
      self.quote = quote.to_h.slice("exact", "prefix", "suffix").transform_values(&:to_s)
      self.position = position.to_h.slice("start", "end").transform_values(&:to_i)
      self.comment = nil if comment.blank?
    end

    # Bumping the article's revision lets sync clients refresh its
    # highlight count when a highlight changes.
    def touch_article
      article.touch_revision if article.persisted?
    end
end
