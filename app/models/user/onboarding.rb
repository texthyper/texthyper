# The two emails a new account gets after the login email: a personal note
# from Marc a day after signup, asking what brought them here, and two days
# later one nudge picked by what they have done so far. Readers get no
# nudge. Sent by the hourly recurring task (config/recurring.yml); accounts
# older than a week are left alone, so a pause in the task doesn't mail
# people long after they signed up. An address typed into the login form
# makes an account before its code is entered, so only accounts that have
# signed in somewhere (a session, or an app's or extension's token) count.
module User::Onboarding
  extend ActiveSupport::Concern

  WINDOW = 7.days

  included do
    generates_token_for :onboarding_unsubscribe

    scope :signed_in_once, -> { where(id: Session.select(:user_id)).or(where(id: ApiToken.select(:user_id))) }
    scope :onboarding, -> { signed_in_once.where(created_at: WINDOW.ago.., onboarding_unsubscribed_at: nil).where.not(email_address: AppReview.email) }
    scope :due_onboarding_note, -> { onboarding.where(onboarding_note_sent_at: nil, created_at: ..1.day.ago) }
    scope :due_onboarding_nudge, -> { onboarding.where(onboarding_nudge_sent_at: nil, onboarding_note_sent_at: ..2.days.ago) }
  end

  class_methods do
    def send_onboarding_emails
      due_onboarding_note.find_each(&:send_onboarding_note)
      due_onboarding_nudge.find_each(&:send_onboarding_nudge)
    end
  end

  def send_onboarding_note
    update_column :onboarding_note_sent_at, Time.current
    OnboardingMailer.with(user: self).note.deliver_later
  end

  def send_onboarding_nudge
    update_column :onboarding_nudge_sent_at, Time.current
    if (nudge = onboarding_nudge)
      OnboardingMailer.with(user: self).public_send(nudge).deliver_later
    end
  end

  # How to save for someone who hasn't yet, reading tips for a library nobody
  # has read from, nothing for a reader. Starter articles count for neither.
  def onboarding_nudge
    if articles.saved_by_reader.none?
      :first_save
    elsif !reading?
      :reading_tips
    end
  end

  def unsubscribe_from_onboarding
    update!(onboarding_unsubscribed_at: Time.current)
  end

  private
    def reading?
      articles.saved_by_reader.merge(Article.where(progress_fraction: 0.2..).or(Article.archived)).exists?
    end
end
