class User < ApplicationRecord
  include AppPromo, ExtractionPacing, Founding, Onboarding, Preferences, ReviewAsk, Setup, StarterArticles

  has_one :login_code, dependent: :destroy
  has_many :sessions, dependent: :destroy
  has_many :api_tokens, dependent: :destroy
  # OAuth sign-ins of MCP clients (config/initializers/doorkeeper.rb).
  has_many :oauth_access_grants, class_name: "Doorkeeper::AccessGrant", foreign_key: :resource_owner_id, inverse_of: false, dependent: :delete_all
  has_many :oauth_access_tokens, class_name: "Doorkeeper::AccessToken", foreign_key: :resource_owner_id, inverse_of: false, dependent: :delete_all
  has_many :articles, dependent: :destroy
  has_many :folders, -> { order(:position, :name) }, dependent: :destroy
  has_many :tags, -> { order(:name) }, dependent: :destroy
  has_many :highlights, dependent: :destroy
  has_many :deletions, dependent: :destroy
  has_many :exports, dependent: :destroy
  has_many :imports, dependent: :destroy
  has_many :mcp_feedbacks, dependent: :delete_all
  has_many :prompt_events, dependent: :delete_all

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  validates :email_address, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validate :email_address_complete, if: -> { email_address.present? && will_save_change_to_email_address? }

  # The one-click link in a login email (Sessions::PasswordlessesController).
  # Tied to the address, so a link sent to an old one stops working when it
  # changes.
  generates_token_for :sign_in, expires_in: 1.day do
    email_address
  end

  # Whether new accounts may be created. Open by default; a personal
  # instance sets ALLOW_SIGNUPS=false once its owner has signed up.
  def self.signups_allowed?
    ActiveModel::Type::Boolean.new.cast(ENV.fetch("ALLOW_SIGNUPS", "true"))
  end

  # Sends a login email: the code and the link. A new account gets the
  # welcome version of it. The App Review account gets none (AppReview).
  # return_to is where the link leads once logged in, Home without it.
  def send_login_email(welcome: false, return_to: nil)
    return if AppReview.account?(self)

    mailer = UserMailer.with(user: self, return_to:)
    (welcome ? mailer.welcome : mailer.login_code).deliver_later
  end

  # The code that confirms deleting the account from an app, so a leaked
  # token alone can't. It is a login code like any other (it proves the
  # inbox), so it also replaces one that is waiting.
  def send_deletion_code
    UserMailer.with(user: self).deletion_code.deliver_later unless AppReview.account?(self)
  end

  # A large library takes longer to destroy than a request may run, so the
  # account is shut at once and destroyed by a job: every device and browser
  # is signed out, and the address is free to sign up with again straight
  # away instead of logging back in to the account being destroyed.
  def destroy_later
    transaction do
      api_tokens.delete_all
      oauth_access_grants.delete_all
      oauth_access_tokens.delete_all
      sessions.delete_all
      LoginCode.where(user: self).delete_all
      update_columns email_address: "deleted-#{id}-#{SecureRandom.hex(4)}@deleted.invalid", updated_at: Time.current
    end
    DestroyUserJob.perform_later(self)
  end

  private
    # name@gmail passes the format check but no email can reach it.
    def email_address_complete
      errors.add :email_address, "looks incomplete. Check the part after the @" unless EmailAddress.new(email_address).complete?
    end
end
