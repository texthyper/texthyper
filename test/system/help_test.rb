require "application_system_test_case"

class HelpTest < ApplicationSystemTestCase
  test "the help page explains the bookmarklet instead of following it, and leads to the API reference" do
    visit "http://localhost/help"
    assert_selector "h1", text: "Help"

    message = accept_alert { click_on "Save to Texthyper" }
    assert_match "Drag this button to your bookmarks bar", message
    assert_current_path "/help"

    within("#api") { click_on "API reference" }
    assert_current_path "/docs/api"
    assert_title "API reference: save, read and highlight · Texthyper"
    assert_selector "#reference"
  end
end
