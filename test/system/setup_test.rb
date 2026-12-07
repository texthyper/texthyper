require "application_system_test_case"

class SetupTest < ApplicationSystemTestCase
  setup do
    @user = users(:other)
    sign_in_as @user
  end

  test "dismissing a card and importing from the Home card" do
    assert_selector "#setup_extension"
    within("#setup_extension") { click_on "Dismiss" }
    assert_no_selector "#setup_extension"
    assert_selector "#setup_import"
    assert_equal %w[ extension ], @user.reload.dismissed_setup_steps

    Dir.mktmpdir do |dir|
      path = File.join(dir, "urls.txt")
      File.write(path, "https://example.com/one\n")
      within("#setup_import") { attach_file "file", path, make_visible: true }
      assert_selector "#setup_import", text: "Importing urls.txt"
    end
    assert_current_path root_path
  end
end
