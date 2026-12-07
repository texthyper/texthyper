# An address mail no longer goes to: a hard bounce or a spam complaint,
# reported by SES through Webhooks::SesController. ApplicationMailer checks
# it before every send.
class Suppression < ApplicationRecord
  REASONS = %w[ hard_bounce spam_complaint ].freeze

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true, uniqueness: true
  validates :reason, inclusion: { in: REASONS }
  validates :suppressed_at, presence: true

  def self.suppressed?(email)
    exists?(email: normalize_value_for(:email, email))
  end

  def self.record(email, reason:, at: Time.current)
    find_or_initialize_by(email:).tap do |suppression|
      suppression.update!(reason:, suppressed_at: at)
    end
  end
end
