require "test_helper"

class TagTest < ActiveSupport::TestCase
  test "named finds case-insensitively or creates, stripping a leading #" do
    assert_equal tags(:management), Tag.named(users(:marc), " #Management ")
    assert_difference "Tag.count", 1 do
      assert_equal "python", Tag.named(users(:marc), "python").name
    end
    assert_nil Tag.named(users(:marc), "  ")
  end

  test "names are unique per user, case-insensitively" do
    assert_not users(:marc).tags.new(name: "MANAGEMENT").valid?
    assert users(:other).tags.new(name: "management").valid?
  end
end
