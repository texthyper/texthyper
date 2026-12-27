require "test_helper"

class User::OnboardingTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @new = User.create!(email_address: "new@example.com")
    @new.sessions.create!
    User.where.not(id: @new).update_all(created_at: 1.month.ago)
  end

  test "the personal note goes out a day after signup, once" do
    travel 23.hours
    assert_no_enqueued_emails { User.send_onboarding_emails }

    travel 2.hours
    assert_enqueued_email_with OnboardingMailer, :note, params: { user: @new } do
      User.send_onboarding_emails
    end
    assert_no_enqueued_emails { User.send_onboarding_emails }
  end

  test "the nudge follows two days after the note, picked by what the account has done" do
    @new.update_columns(onboarding_note_sent_at: 2.days.ago, created_at: 3.days.ago)
    assert_enqueued_email_with OnboardingMailer, :first_save, params: { user: @new } do
      User.send_onboarding_emails
    end
    assert_no_enqueued_emails { User.send_onboarding_emails }
  end

  test "the nudge is reading tips once something is saved, and nothing for a reader" do
    article = @new.articles.create!(url: "https://example.com/a", title: "A")
    assert_equal :reading_tips, @new.onboarding_nudge

    article.update!(progress_fraction: 0.5)
    assert_nil @new.onboarding_nudge

    article.update!(progress_fraction: 0, archived: true)
    assert_nil @new.onboarding_nudge
  end

  test "starter articles count as neither a save nor reading" do
    @new.add_starter_articles
    assert_equal :first_save, @new.onboarding_nudge

    @new.articles.update_all(progress_fraction: 1, archived: true)
    assert_equal :first_save, @new.onboarding_nudge

    @new.articles.create!(url: "https://example.com/a", title: "A")
    assert_equal :reading_tips, @new.onboarding_nudge
  end

  test "an address typed into the login form but never signed in gets nothing" do
    @new.sessions.delete_all
    travel 25.hours
    assert_no_enqueued_emails { User.send_onboarding_emails }

    @new.api_tokens.create!(device_name: "iPhone", platform: "ios")
    assert_enqueued_emails(1) { User.send_onboarding_emails }
  end

  test "accounts older than a week and unsubscribed ones get nothing" do
    @new.update_columns(created_at: 8.days.ago)
    assert_no_enqueued_emails { User.send_onboarding_emails }

    @new.update_columns(created_at: 2.days.ago, onboarding_unsubscribed_at: Time.current)
    assert_no_enqueued_emails { User.send_onboarding_emails }
  end
end
