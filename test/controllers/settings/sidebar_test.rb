require "test_helper"

# The settings sidebar (settings/_nav): the pages, a search over what is on
# them, and a way back. SettingsHelper keeps the search index by hand, so
# the first test also checks every entry still lands on something.
class Settings::SidebarTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:marc)
  end

  test "lists the pages and a search over what is on them" do
    get settings_account_path
    assert_response :success
    assert_select "aside a", text: "Back to app"
    assert_select "aside input[type=search]"
    assert_select "aside a[aria-current=page]", text: "Account"
    assert_select "aside a[href=?]", settings_library_path, text: "Library"
    assert_select "aside .nav-label", text: "Folders", count: 0

    results = css_select("aside [data-settings-search-target=result]").map { |a| a["href"] }
    assert_includes results, "#{settings_account_path}#api_tokens"
    assert_includes results, "#{settings_library_path}#import"

    results.group_by { |href| href.split("#").first }.each do |path, hrefs|
      get path
      assert_response :success
      hrefs.filter_map { |href| href.split("#").second }.uniq.each do |anchor|
        assert_select "##{anchor}", 1, "#{path} has nothing at ##{anchor}"
      end
    end
  end

  test "back to app returns to the page you came from" do
    get settings_account_path, headers: { "Referer" => liked_url }
    assert_select "aside a[href=?]", liked_path, text: "Back to app"

    get settings_library_path, headers: { "Referer" => settings_account_url }
    assert_select "aside a[href=?]", liked_path, text: "Back to app"
  end

  test "back to app falls back to home" do
    get settings_account_path
    assert_select "aside a[href=?]", root_path, text: "Back to app"
  end
end
