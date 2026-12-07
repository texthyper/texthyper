require "test_helper"

class Settings::LibrariesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:marc)
    sign_in_as @user
  end

  test "shows the library page, import first" do
    get settings_library_path
    assert_response :success
    assert_equal %w[ Import Export ], css_select("section h2").map(&:text)
    assert_select "select[name=source] option", Import::SOURCES.size + 1
  end

  test "the guide to finding an export is open until something is imported" do
    get settings_library_path
    assert_select "#import details[open]", text: /Where to find your export/

    @user.imports.create!(source: "pocket", status: "done", filename: "pocket.csv", file: { io: StringIO.new("url\n"), filename: "pocket.csv" })
    get settings_library_path
    assert_select "#import details", text: /Where to find your export/ do |details|
      assert_nil details.first["open"]
    end
  end

  test "/import goes to the import section" do
    get import_path
    assert_redirected_to "http://app.localhost/settings/library#import"
  end

  test "starts an export and offers the download once built" do
    assert_enqueued_with(job: ExportJob) do
      post settings_exports_path, params: { with_images: "0" }
    end
    assert_redirected_to settings_library_path
    export = @user.exports.last
    assert_not export.with_images
    perform_enqueued_jobs
    get settings_library_path
    assert_select "a", text: "Download"
    get settings_export_path(export)
    assert_response :redirect
    assert_match %r{/rails/active_storage/}, response.location
  end

  test "a new export replaces the old one" do
    @user.exports.create!(status: "done")
    post settings_exports_path
    assert_equal 1, @user.exports.count
  end

  test "uploads an import" do
    file = Rack::Test::UploadedFile.new(StringIO.new("title,url,time_added,tags,status\nX,https://example.com/x,1,,unread\n"), "text/csv", original_filename: "pocket.csv")
    assert_enqueued_with(job: ImportJob) do
      post settings_imports_path, params: { source: "auto", file: file }
    end
    import = @user.imports.last
    assert_equal "pocket.csv", import.filename
    perform_enqueued_jobs
    assert import.reload.done?, import.error_message
    assert_equal "pocket", import.source
    assert_equal 1, import.articles_count
    get settings_library_path
    assert_select "li", /pocket\.csv/
  end

  test "rejects an import without a file" do
    post settings_imports_path, params: { source: "pocket" }
    assert_redirected_to settings_library_path
    assert_match(/File is required/, flash[:alert])
  end

  test "cannot download another user's export" do
    export = users(:other).exports.create!(status: "done")
    get settings_export_path(export)
    assert_response :not_found
  end
end
