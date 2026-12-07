require "test_helper"

class UserMailerTest < ActionMailer::TestCase
  test "the welcome email points to the extension, the import and the iPhone app" do
    email = UserMailer.with(user: users(:other)).welcome
    html, text = email.html_part.body.to_s, email.text_part.body.to_s

    [ "http://localhost/#everywhere", "http://app.localhost/settings/library#import", Rails.configuration.texthyper.app_store_url ].each do |url|
      assert_includes html, url
      assert_includes text, url
    end
    assert_operator html.index("@texthyper.com #"), :>, html.index(Rails.configuration.texthyper.app_store_url), "the autofill line stays last"
  end

  test "the login email has no setup list" do
    email = UserMailer.with(user: users(:other)).login_code
    assert_not_includes email.html_part.body.to_s, "Three things"
  end
end
