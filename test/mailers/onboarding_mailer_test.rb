require "test_helper"

class OnboardingMailerTest < ActionMailer::TestCase
  test "the note is plain text from Marc, replies to his inbox, with an unsubscribe link and header" do
    email = OnboardingMailer.with(user: users(:other)).note

    assert_equal [ "marc@texthyper.com" ], email.from
    assert_equal [ "hey@marckohlbrugge.com" ], email.reply_to
    assert_equal "text/plain", email.mime_type
    assert_includes email.body.to_s, "what were you using before"
    assert_includes email.body.to_s, "/unsubscribe?token="
    assert_equal "List-Unsubscribe=One-Click", email["List-Unsubscribe-Post"].value
  end

  test "reading tips link the latest save" do
    email = OnboardingMailer.with(user: users(:marc)).reading_tips
    latest = users(:marc).articles.order(created_at: :desc).first

    assert_includes email.body.to_s, "http://app.localhost/articles/#{latest.id}"
  end
end
