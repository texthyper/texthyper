require "test_helper"

class EmailAddressTest < ActiveSupport::TestCase
  test "a near miss of a common provider gets the provider" do
    assert_equal "pat@gmail.com", EmailAddress.new("pat@gmai.com").suggestion
    assert_equal "pat@gmail.com", EmailAddress.new("pat@gmial.com").suggestion
    assert_equal "pat@hotmail.com", EmailAddress.new("pat@hotmial.com").suggestion
    assert_equal "pat@outlook.com", EmailAddress.new("pat@outlok.com").suggestion
    assert_equal "pat@gmail.com", EmailAddress.new("pat@gmail.co").suggestion
  end

  test "an incomplete domain gets its likely ending" do
    assert_equal "pat@gmail.com", EmailAddress.new("pat@gmail").suggestion
    assert_equal "pat@gmail.com", EmailAddress.new("pat@gmailxom").suggestion
    assert_equal "pat@me.com", EmailAddress.new("pat@me").suggestion
    assert_equal "pat@acme.com", EmailAddress.new("pat@acme.con").suggestion
    assert_equal "pat@alias.simplelogin.com", EmailAddress.new("pat@alias.simplelogin").suggestion
  end

  test "addresses that look right get no suggestion" do
    %w[ pat@gmail.com pat@mail.com pat@acme.com pat@yahoo.de pat@outlook.de pat@yahoo.co.jp pat@hotmail.co.uk pat@pm.me pat@protonmail.ch ].each do |address|
      assert_nil EmailAddress.new(address).suggestion, address
    end
  end

  test "complete means the domain has a real ending" do
    assert EmailAddress.new("pat@acme.com").complete?
    assert EmailAddress.new(" Pat@Acme.co.uk ").complete?
    assert_not EmailAddress.new("pat@gmail").complete?
    assert_not EmailAddress.new("pat@alias.simplelogin").complete?
    assert_not EmailAddress.new("pat@acme.con").complete?
  end

  test "an address too long to get mail is neither complete nor corrected" do
    assert_not EmailAddress.new("pat@#{"a." * 200}com").complete?
    assert_nil EmailAddress.new("#{"p" * 300}@gmai.com").suggestion
  end
end
