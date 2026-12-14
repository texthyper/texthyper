require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "email is normalized and must be valid and unique" do
    user = User.new(email_address: "  NEW@Example.com ")
    assert user.valid?
    assert_equal "new@example.com", user.email_address
    assert_not User.new(email_address: "marc@example.com").valid?
    assert_not User.new(email_address: "nope").valid?
  end

  test "an address whose domain has no real ending is refused, but only when it changes" do
    user = User.new(email_address: "new@gmail")
    assert_not user.valid?
    assert_includes user.errors.full_messages, "Email address looks incomplete. Check the part after the @"

    users(:marc).update_columns email_address: "marc@legacy"
    assert users(:marc).valid?
  end

  test "preferences fall back to defaults and are validated on update" do
    marc = users(:marc)
    assert_equal "sepia", marc.theme
    assert_equal "georgia", marc.font
    assert_equal 3, marc.font_size
    assert marc.auto_dark

    marc.update_preferences("theme" => "neon", "font_size" => "12", "justify" => "1", "unknown" => "x")
    marc.reload
    assert_equal "light", marc.theme
    assert_equal 7, marc.font_size
    assert marc.justify
    assert_not marc.preferences.key?("unknown")
  end

  test "accounts are founding until the founding limit is reached, and a deleted one frees its place" do
    User.update_all(founding: true)

    User.stub(:founding_limit, 3) do
      assert User.create!(email_address: "third@example.com").founding

      fourth = User.create!(email_address: "fourth@example.com")
      assert_not fourth.founding
      assert_equal 3, User.founding.count

      users(:other).destroy
      assert User.create!(email_address: "fifth@example.com").founding
    end
  end

  test "signups can be closed by environment" do
    assert User.signups_allowed?
    ENV["ALLOW_SIGNUPS"] = "false"
    assert_not User.signups_allowed?
  ensure
    ENV.delete("ALLOW_SIGNUPS")
  end
end
