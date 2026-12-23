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

  test "the first-save nudge links both phone apps" do
    body = OnboardingMailer.with(user: users(:other)).first_save.body.to_s

    assert_includes body, "iPhone and iPad: #{Rails.configuration.texthyper.app_store_url}"
    assert_includes body, "Android: #{Rails.configuration.texthyper.play_store_url}"
  end

  test "reading tips link the library and name none of the reader's articles" do
    body = OnboardingMailer.with(user: users(:marc)).reading_tips.body.to_s

    assert_includes body, "http://app.localhost/\n"
    users(:marc).articles.each { |article| assert_not_includes body, article.display_title }
  end

  test "the late code email links the login and can be unsubscribed from" do
    email = OnboardingMailer.with(user: users(:other)).late_code

    assert_equal "Your Texthyper login code", email.subject
    assert_equal [ "hey@marckohlbrugge.com" ], email.reply_to
    assert_equal "text/plain", email.mime_type
    assert_includes email.body.to_s, "https://app.texthyper.com\n"
    assert_includes email.body.to_s, "/unsubscribe?token="
  end

  test "the review ask links one store plainly, and lists several" do
    user = users(:marc)
    user.api_tokens.update_all(last_used_at: Time.current)
    email = OnboardingMailer.with(user: user).review_ask

    assert_equal [ "hey@marckohlbrugge.com" ], email.reply_to
    assert_includes email.body.to_s, "\n\nhttps://apps.apple.com/app/id6827296855?action=write-review\n\n"
    assert_includes email.body.to_s, "/unsubscribe?token="

    user.api_tokens.create!(device_name: "Chrome on Mac extension", platform: "extension", last_used_at: Time.current)
    body = OnboardingMailer.with(user: user, wrote: true).review_ask.body.to_s
    assert_includes body, "Thanks again for writing to me."
    assert_includes body, "- App Store: https://apps.apple.com/app/id6827296855?action=write-review\n- Chrome Web Store: #{Rails.configuration.texthyper.chrome_web_store_url}/reviews\n"
  end

  test "the review ask links Google Play and the Firefox reviews page" do
    user = users(:other)
    user.api_tokens.create!(device_name: "Pixel", platform: "android", last_used_at: Time.current)
    user.api_tokens.create!(device_name: "Firefox on Linux extension", platform: "extension", last_used_at: Time.current)
    body = OnboardingMailer.with(user: user).review_ask.body.to_s

    assert_includes body, "- Google Play: https://play.google.com/store/apps/details?id=com.texthyper.app\n"
    assert_includes body, "- Firefox Add-ons: https://addons.mozilla.org/firefox/addon/texthyper/reviews/\n"
  end
end
