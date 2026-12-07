require "test_helper"

class LoginCodeTest < ActiveSupport::TestCase
  setup { @user = users(:marc) }

  test "a code is six digits, shown as 123-456, and single use" do
    code = LoginCode.generate_for(@user)
    assert_match(/\A\d{6}\z/, code)
    assert_equal "#{code[0, 3]}-#{code[3, 3]}", LoginCode.format_display(code)

    assert_equal @user, LoginCode.authenticate(@user, LoginCode.format_display(code))
    assert_nil LoginCode.authenticate(@user, code)
  end

  test "a new code replaces the old one" do
    old = LoginCode.generate_for(@user)
    new = LoginCode.generate_for(@user)
    assert_equal 1, LoginCode.where(user: @user).count
    assert_nil LoginCode.authenticate(@user, old)
    assert_equal @user, LoginCode.authenticate(@user, new)
  end

  test "a code expires" do
    code = LoginCode.generate_for(@user)
    travel LoginCode::EXPIRATION + 1.second
    assert_nil LoginCode.authenticate(@user, code)
  end

  test "five wrong guesses burn the code" do
    code = LoginCode.generate_for(@user)
    LoginCode::MAX_ATTEMPTS.times { assert_nil LoginCode.authenticate(@user, "000000") }
    assert_nil LoginCode.authenticate(@user, code)
    assert_nil LoginCode.find_by(user: @user)
  end
end
