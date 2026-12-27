require "test_helper"

class SetupStepsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(email_address: "new@example.com")
    sign_in_as @user
  end

  test "home leads with the extension and shows the other two steps under it" do
    get root_path, headers: { "User-Agent" => chrome }
    assert_select "#setup > #setup_extension[data-lead] h2", "Add Texthyper to Chrome"
    assert_select "#setup #setup_import form[action='#{settings_imports_path}'] input[type=file]"
    assert_select "#setup #setup_app a[href='#{Rails.configuration.texthyper.app_store_url}']", "Download on the App Store"
    assert_select "#app_promo", count: 0
  end

  test "the extension card offers the bookmarklet until the store listing exists, then the store" do
    with_texthyper_config(chrome_web_store_url: nil) do
      get root_path, headers: { "User-Agent" => chrome }
      assert_select "#setup_extension", /on its way to the store/
      assert_select "#setup_extension a[href^='javascript:']"
    end

    with_texthyper_config(chrome_web_store_url: "https://chromewebstore.google.com/detail/texthyper") do
      get root_path, headers: { "User-Agent" => chrome }
      assert_select "#setup_extension a[href='https://chromewebstore.google.com/detail/texthyper']", "Add to Chrome"
    end
  end

  test "phones get no extension card" do
    get root_path, headers: { "User-Agent" => "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1" }
    assert_select "#setup_extension", count: 0
    assert_select "#setup_app[data-lead] h2", "Get the iPhone app"
  end

  test "Android phones get the Android app, until it signs in" do
    android = "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0.0.0 Mobile Safari/537.36"
    get root_path, headers: { "User-Agent" => android }
    assert_select "#setup_app[data-lead] a[href=?]", Rails.configuration.texthyper.play_store_url, text: "Get it on Google Play"
    assert_select "#setup_extension", count: 0

    @user.api_tokens.create!(device_name: "Pixel 9", platform: "android")
    get root_path, headers: { "User-Agent" => android }
    assert_select "#setup_app", count: 0
  end

  test "Home offers to save a first article above the starter articles, until one is saved" do
    @user.add_starter_articles
    get root_path, headers: { "User-Agent" => chrome }
    assert_select "#first_article form[action='#{articles_path}'] input[name='article[url]']"
    assert_select "#empty_list", count: 0
    assert_select "#articles", /Welcome to Texthyper/

    assert_difference -> { @user.articles.count } do
      post articles_path, params: { article: { url: "https://example.com/essay" } }
    end
    assert_redirected_to root_path

    get root_path, headers: { "User-Agent" => chrome }
    assert_select "#first_article", count: 0
    assert_select "#setup_extension[data-lead]"
  end

  test "dismissing the lead step leaves the others small" do
    delete setup_step_path("extension"), as: :turbo_stream
    get root_path, headers: { "User-Agent" => chrome }
    assert_select "#setup_extension", count: 0
    assert_select "[data-lead]", count: 0
    assert_select "#setup_import"
    assert_select "#first_article h2", "Save your first article"
  end

  test "the cards are on Home only" do
    folder = @user.folders.create!(name: "Essays")
    get folder_path(folder)
    assert_select "#setup", count: 0
    assert_select "#app_promo"
  end

  test "a running import shows its progress instead of the drop area" do
    import = @user.imports.new(source: "auto", status: "running", filename: "pocket.csv")
    import.save!(validate: false)
    get root_path
    assert_select "#setup_import", /Importing pocket.csv/
    assert_select "#setup_import input[type=file]", count: 0
  end

  test "dismissing a card removes it and keeps the others" do
    delete setup_step_path("import"), as: :turbo_stream
    assert_response :success
    assert_equal %w[ import ], @user.reload.dismissed_setup_steps

    get root_path
    assert_select "#setup_import", count: 0
    assert_select "#setup_app"
  end

  test "dismissing the app card also removes the sidebar's app promo" do
    delete setup_step_path("app"), as: :turbo_stream
    assert_match %r{<turbo-stream action="remove" target="app_promo">}, response.body
    assert @user.reload.app_promo_dismissed_at

    get root_path
    assert_select "#setup_app", count: 0
    assert_select "#app_promo", count: 0
  end

  test "an unknown step is not found" do
    delete setup_step_path("nope")
    assert_response :not_found
  end

  test "an import from the Home card comes back to Home" do
    file = Rack::Test::UploadedFile.new(StringIO.new("url\nhttps://example.com/x\n"), "text/csv", original_filename: "links.csv")
    post settings_imports_path, params: { source: "auto", file: file }, headers: { "Referer" => root_url }
    assert_redirected_to root_url
  end

  private
    def chrome
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0.0.0 Safari/537.36"
    end

    def with_texthyper_config(**values)
      config = Rails.configuration.texthyper
      previous = values.keys.index_with { |key| config[key] }
      values.each { |key, value| config[key] = value }
      yield
    ensure
      previous.each { |key, value| config[key] = value }
    end
end
