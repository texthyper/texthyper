require "test_helper"

class User::ReviewAskTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @user = User.create!(email_address: "regular@example.com")
    @user.api_tokens.create!(device_name: "iPhone", platform: "ios", last_used_at: 1.hour.ago)
    save_on 3.days.ago
    save_on 1.day.ago
  end

  test "asks someone who came back on another day, once" do
    assert_enqueued_email_with OnboardingMailer, :review_ask, params: { user: @user, wrote: false } do
      User.send_review_asks
    end
    assert_equal [ "review", "emailed", "ios" ], @user.prompt_events.last.then { [ it.prompt, it.name, it.platform ] }

    assert_no_enqueued_emails { User.send_review_asks }
    assert_no_enqueued_emails { @user.send_review_ask }
  end

  test "thanks those who have written to Marc, and skips the addresses it is told to" do
    assert_enqueued_email_with OnboardingMailer, :review_ask, params: { user: @user, wrote: true } do
      User.send_review_asks(wrote: [ "Regular@Example.com" ])
    end

    @user.prompt_events.delete_all
    assert_no_enqueued_emails { User.send_review_asks(skip: [ "Regular@Example.com" ]) }
  end

  test "one sitting past midnight, or nothing lately, isn't regular" do
    @user.articles.first.update_columns(created_at: 2.days.ago.end_of_day)
    @user.articles.last.update_columns(created_at: 2.days.ago.end_of_day + 2.hours)
    assert_empty User.due_review_ask

    @user.articles.update_all(created_at: 20.days.ago)
    @user.articles.last.update_columns(created_at: 15.days.ago)
    assert_empty User.due_review_ask
  end

  test "an import counts for nothing until its articles are read" do
    @user.articles.update_all(saved_via: "import")
    assert_empty User.due_review_ask

    @user.articles.first.update_progress(fraction: 0.1, at: 2.days.ago)
    @user.articles.last.update_progress(fraction: 0.1)
    assert_equal [ @user ], User.due_review_ask
  end

  test "leaves out the unsubscribed, bounced addresses and those who already went to rate it" do
    @user.update_columns(onboarding_unsubscribed_at: Time.current)
    assert_empty User.due_review_ask

    @user.update_columns(onboarding_unsubscribed_at: nil)
    %w[ requested rated ].each do |name|
      event = @user.prompt_events.create!(prompt: "review", name:, platform: "ios")
      assert_empty User.due_review_ask
      event.destroy!
    end

    Suppression.record(@user.email_address, reason: "hard_bounce")
    assert_empty User.due_review_ask
  end

  test "links the stores of what they use, and asks nobody who only uses the website" do
    @user.api_tokens.create!(device_name: "Firefox on Linux extension", platform: "extension", last_used_at: 1.hour.ago)
    @user.api_tokens.create!(device_name: "Chrome on Mac extension", platform: "extension", last_used_at: 1.month.ago)
    assert_equal %i[ app_store firefox_addons ], @user.review_stores

    @user.api_tokens.delete_all
    @user.api_tokens.create!(device_name: "Edge on Windows extension", platform: "extension", last_used_at: 1.hour.ago)
    assert_empty User.due_review_ask

    @user.api_tokens.create!(device_name: "Safari on Mac extension", platform: "extension", last_used_at: 1.hour.ago)
    assert_equal %i[ app_store ], @user.review_stores
  end

  private
    def save_on(time)
      article = @user.articles.create!(url: "https://example.com/#{time.to_i}", title: "A", saved_via: "ios")
      article.update_columns(created_at: time)
    end
end
