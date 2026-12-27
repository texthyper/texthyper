# One email from Marc asking someone who keeps coming back to rate Texthyper,
# with a link to each store they got it from. Nothing sends it on its own: it
# is run by hand (User.send_review_asks) for the people it is meant for. Each
# ask is counted as a PromptEvent, which also keeps anyone from being asked
# twice, by email or after they rated from an app.
module User::ReviewAsk
  extend ActiveSupport::Concern

  # Syncing in the background touches a token too, so coming back is judged
  # by what someone did: saved, read, archived or highlighted something. The
  # gap keeps one evening that runs past midnight from counting as two days.
  CAME_BACK_AFTER = 20.hours
  RECENT = 14.days

  ASKED = { prompt: "review", name: %w[ requested rated emailed ] }.freeze
  STORE_PLATFORMS = { app_store: "ios", play_store: "android", chrome_web_store: "extension", firefox_addons: "extension" }.freeze

  class_methods do
    # skip: addresses to leave out. wrote: addresses of people who have
    # exchanged emails with Marc, who get a line thanking them for it.
    def send_review_asks(skip: [], wrote: [])
      wrote = wrote.map { |address| normalize_value_for(:email_address, address) }
      due_review_ask(skip:).each { |user| user.send_review_ask(wrote: wrote.include?(user.email_address)) }
    end

    def due_review_ask(skip: [])
      where(onboarding_unsubscribed_at: nil)
        .where.not(email_address: [ AppReview.email, *skip, *Suppression.pluck(:email) ].compact)
        .where.not(id: PromptEvent.where(ASKED).select(:user_id))
        .where(id: ApiToken.where(last_used_at: RECENT.ago..).select(:user_id))
        .select { |user| user.review_stores.any? && user.regular? }
    end
  end

  def send_review_ask(wrote: false)
    with_lock do
      next if prompt_events.exists?(ASKED)

      prompt_events.create!(prompt: "review", name: "emailed", platform: STORE_PLATFORMS.fetch(review_stores.first))
      OnboardingMailer.with(user: self, wrote:).review_ask.deliver_later
    end
  end

  # The stores this person has Texthyper from, phone apps first. The Safari
  # extension comes with the App Store app. Edge's comes from the Chrome Web
  # Store, where a review needs a Google account, so Edge is left out.
  def review_stores
    recent = api_tokens.where(last_used_at: RECENT.ago..)
    extensions = recent.extension.pluck(:device_name)

    [
      (:app_store if recent.ios.exists? || extensions.any? { |name| name.start_with?("Safari") }),
      (:play_store if recent.android.exists?),
      (:chrome_web_store if extensions.any? { |name| name.start_with?("Chrome") }),
      (:firefox_addons if extensions.any? { |name| name.start_with?("Firefox") })
    ].compact
  end

  def regular?
    first, last = active_times.minmax
    last.present? && last >= RECENT.ago && last - first >= CAME_BACK_AFTER
  end

  private
    # An import saves and archives a whole library at once, and starter
    # articles come with the account, so for those only reading them counts.
    # Articles from before saved_via was recorded (November 2026) may be
    # imports too, and are treated the same.
    def active_times
      articles.where.not(saved_via: %w[ import starter ]).pluck(:created_at, :archived_at).flatten.compact +
        articles.where.not(progress_updated_at: nil).pluck(:progress_updated_at) +
        highlights.pluck(:created_at)
    end
end
