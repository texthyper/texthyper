# The six-digit code in a login email, typed into the browser that asked for
# it (LoginCodesController) or sent by the app or extension to the API. The
# email also carries a link for when it is opened on another device.
#
# Stored as an HMAC digest, valid for ten minutes, one active code per user
# (a new one replaces the old) and burnt after five wrong guesses: at most
# five in a million per email sent.
class LoginCode < ApplicationRecord
  LENGTH = 6
  EXPIRATION = 10.minutes
  MAX_ATTEMPTS = 5

  belongs_to :user

  scope :active, -> { where(expires_at: Time.current..) }

  class << self
    # Returns the plaintext code, which only the email ever sees.
    def generate_for(user)
      code = format("%0#{LENGTH}d", SecureRandom.random_number(10**LENGTH))

      # An upsert, so two emails racing (a resend right after the first)
      # cannot trip the unique index and fail a mail job.
      upsert(
        { user_id: user.id, code_digest: digest(code), attempts: 0, expires_at: EXPIRATION.from_now, created_at: Time.current, updated_at: Time.current },
        unique_by: :user_id
      )

      code
    end

    # "123456" as the email shows it: "123-456".
    def format_display(code)
      digits = code.to_s.gsub(/\D/, "")
      half = LENGTH / 2
      "#{digits[0, half]}-#{digits[half, half]}"
    end

    # The user when the code matches their active one, which is then used
    # up. Every call counts as a guess, counted and capped in one UPDATE so
    # concurrent guesses cannot slip past the limit.
    def authenticate(user, code)
      return user if AppReview.code?(user, code)

      record = active.find_by(user:)
      return unless record

      claimed = where(id: record.id).where(attempts: ...MAX_ATTEMPTS)
        .update_all([ "attempts = attempts + 1, updated_at = ?", Time.current ]) == 1

      unless claimed
        record.destroy
        return
      end

      if ActiveSupport::SecurityUtils.secure_compare(record.code_digest, digest(code.to_s.gsub(/\D/, "")))
        record.destroy
        user
      end
    end

    private
      def digest(code)
        OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, code)
      end
  end
end
