require "application_system_test_case"

class HomepageTest < ApplicationSystemTestCase
  test "the visitor's browser gets the primary install button once its store is live" do
    original = Rails.configuration.texthyper
    Rails.configuration.texthyper = original.merge(chrome_web_store_url: nil)
    visit "http://localhost/"
    assert_selector "#browsers li[data-browser=chrome][data-detected]", text: "Your browser"
    assert_selector "#browsers a.button-primary", text: "Save to Texthyper"

    Rails.configuration.texthyper = original.merge(chrome_web_store_url: "https://chromewebstore.google.com/detail/texthyper")
    visit "http://localhost/"
    assert_selector "#browsers li[data-browser=chrome] a.button-primary", text: "Add to Chrome"
    assert_selector "#browsers li[data-browser=brave] a.button-secondary", text: "Add to Brave"
    assert_selector "#browsers a.button-secondary", text: "Save to Texthyper"
  ensure
    Rails.configuration.texthyper = original if original
  end
end
