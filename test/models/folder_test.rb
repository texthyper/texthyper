require "test_helper"

class FolderTest < ActiveSupport::TestCase
  test "takes the next position and a revision" do
    folder = users(:marc).folders.create!(name: "Recipes")
    assert_equal 3, folder.position
    assert_operator folder.revision, :>, folders(:video).revision
  end

  test "names are unique per user" do
    assert_not users(:marc).folders.new(name: "Startups").valid?
    assert users(:other).folders.new(name: "Startups").valid?
  end

  test "destroying unfiles its articles and leaves a tombstone" do
    folder = folders(:startups)
    assert_difference "Deletion.count", 1 do
      folder.destroy
    end
    assert_nil articles(:stevenson).reload.folder
  end
end
