# Apple's reviewers need a way into an app that has no passwords, so one
# account, named in the credentials, accepts a code that never changes:
#
#   app_review:
#     email: appreview@texthyper.com
#     code: "123456"
#
# It gets no login email (nobody reads its inbox) and is otherwise an
# ordinary account; the code goes through the same rate limits as any other.
# Unset in environments that have no reviewer.
module AppReview
  def self.account?(user)
    email.present? && user&.email_address == email
  end

  def self.code?(user, code)
    account?(user) && self.code.present? &&
      ActiveSupport::SecurityUtils.secure_compare(self.code, code.to_s.gsub(/\D/, ""))
  end

  def self.email
    Rails.application.credentials.dig(:app_review, :email).to_s.strip.downcase.presence
  end

  def self.code
    Rails.application.credentials.dig(:app_review, :code).to_s.presence
  end
end
