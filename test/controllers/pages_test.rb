require "test_helper"

# Notes, search and settings: each page renders, and does what it says.
class PagesTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:marc)
    sign_in_as @user
  end

  test "the marketing page is the apex, with or without a session, and app addresses cross over" do
    host! "localhost"
    get "/"
    assert_response :success
    assert_select "h1", text: "Build a library of good ideas."
    assert_select "title", text: "Texthyper · Build a library of good ideas"
    assert_select "meta[name=description][content^='Build a library']"
    assert_select "meta[property='og:title'][content*='Build a library']"
    assert_select "#agents h2", text: "Share your ideas with your AI."
    assert_select "a[href='http://app.localhost/']", text: "Open app"

    get "/settings/account?x=1"
    assert_redirected_to "http://app.localhost/settings/account?x=1"
    get "/rails/active_storage/blobs/proxy/sid/star.png"
    assert_redirected_to "http://app.localhost/rails/active_storage/blobs/proxy/sid/star.png"

    get "/import"
    assert_redirected_to "http://app.localhost/import"

    # An address neither site has is a 404 here, not a redirect to one there.
    get "/no-such-page"
    assert_response :not_found
    assert_select "h1", text: "This page doesn't exist."
    assert_select "meta[name=robots][content=noindex]"
    post "/no-such-page.php"
    assert_response :not_found

    # On the app host the crossing does not apply, so Active Storage's proxy
    # (favicons, thumbnails) is reached rather than redirected to app.app.
    host! "app.localhost"
    get "/rails/active_storage/blobs/proxy/sid/star.png"
    assert_response :not_found
    host! "localhost"

    sign_out
    get "/"
    assert_response :success
    assert_select "a[href='http://app.localhost/signup']", text: "Sign up"
    assert_select "a[href='http://app.localhost/login']", text: "Log in"
  end

  test "an address that isn't a valid URI gets the apex's own 404" do
    host! "localhost"
    # The test client can't parse these either, so the path goes in as Puma passes it.
    [ "/blog/[year]/[slug]", "/_astro/[chunk-name]%2E[hash]%2Ejs", "/tags/[name]" ].each do |path|
      get "/", env: { "PATH_INFO" => path }
      assert_response :not_found
      assert_select "h1", text: "This page doesn't exist."
    end
  end

  test "the privacy policy and terms are on the apex, linked from the footer and the login form" do
    sign_out
    host! "localhost"

    get "/"
    assert_select "footer a[href='/privacy']", text: "Privacy"
    assert_select "footer a[href='/terms']", text: "Terms"

    get "/privacy"
    assert_response :success
    assert_select "title", text: "Privacy Policy · Texthyper"
    assert_select "h1", text: "Privacy Policy"
    assert_select "li", text: /activeTab/
    assert_select "a[href='/terms']", text: "Terms of Service"
    assert_select "header a[href='/#how']", text: "How it works"

    get "/terms"
    assert_response :success
    assert_select "h1", text: "Terms of Service"
    assert_select "li", text: /first 1,000 accounts/
    assert_select "footer a[href='/privacy']"

    host! "app.localhost"
    get "/privacy"
    assert_response :not_found

    get login_path
    assert_select "a[href='http://localhost/terms']", text: "Terms"
    assert_select "a[href='http://localhost/privacy']", text: "Privacy Policy"
  end

  test "the MCP setup page is on the apex, linked from the homepage, the footer and Settings" do
    sign_out
    host! "localhost"

    get "/"
    assert_select "#agents a[href='/mcp']", text: "Cursor and other MCP clients"
    assert_select "#agents a[href='https://chatgpt.com/plugins/plugin_asdk_app_6af9dcaa4a188191a0312135b9ae3a9e']", text: /Add to ChatGPT/
    assert_select "#agents a[href='https://claude.ai/directory/texthyper']", text: /Add to Claude/
    assert_select "footer a[href='/mcp']", text: "AI assistants"

    get "/mcp"
    assert_response :success
    assert_select "title", text: "Connect Claude, ChatGPT and other AI assistants · Texthyper"
    assert_select "#endpoint", text: "http://app.localhost/mcp"
    assert_select "#chatgpt", text: /Add custom MCP server/
    assert_select "#chatgpt a[href='https://chatgpt.com/plugins/plugin_asdk_app_6af9dcaa4a188191a0312135b9ae3a9e']"
    assert_select "#claude", text: /Add custom connector/
    assert_select "#claude a[href='https://claude.ai/directory/texthyper']"
    assert_select "#cursor pre", text: /"url": "http:\/\/app.localhost\/mcp"/
    assert_select "#claude-code pre", text: /claude mcp add --transport http texthyper http:\/\/app.localhost\/mcp/
    assert_select "#codex pre", text: /bearer_token_env_var/
    assert_select "dt", text: "create_highlight"
    assert_select "a[href='http://app.localhost/settings#api_tokens']"

    host! "app.localhost"
    sign_in_as @user
    get settings_account_path
    assert_select "#mcp a[href='http://localhost/mcp']"
  end

  test "the footer says who makes it" do
    host! "localhost"
    sign_out
    get "/"
    assert_select "footer a[href='https://x.com/marckohlbrugge']", text: "Made by Marc Köhlbrugge"
    assert_select "footer a[href='https://marc.io']", text: "Blog"
  end

  test "the marketing page offers the founding tier in the hero and the final call to action" do
    host! "localhost"
    sign_out
    User.update_all(founding: true)

    get "/"
    assert_select "p", text: /Free for the first 1,000 accounts\./, count: 2
    assert_select "button[data-dialog-id-value=why_free]", text: "Why?", count: 2
    assert_select "dialog#why_free", text: /first 1,000 to sign up/
    assert_select "dialog#why_free a[href='/terms']"
    assert_select "main a[href='http://app.localhost/signup']", text: "Sign up for free", count: 2

    User.stub(:founding_taken, 1_000) do
      get "/"
      assert_select "p", text: "All 1,000 founding accounts are taken.", count: 2
      assert_select "p", text: /Free for the first/, count: 0
      assert_select "dialog#why_free", count: 0
      assert_select "main a[href='http://app.localhost/signup']", text: "Sign up", count: 2
    end

    ENV["ALLOW_SIGNUPS"] = "false"
    get "/"
    assert_select "p", text: /founding|1,000/, count: 0
  ensure
    ENV.delete("ALLOW_SIGNUPS")
  end

  test "the marketing page links each browser to its store, or says it is coming" do
    host! "localhost"
    with_stores chrome_web_store_url: nil, firefox_addon_url: nil, safari_extension_url: nil, edge_addon_url: nil do
      get "/"
      assert_select "#browsers li[data-browser]", count: 5
      assert_select "#browsers li[data-browser=firefox] img[src*='browsers/firefox']"
      assert_select "#browsers li", text: /Coming soon/, count: 5
      assert_select "#browsers a.button-primary[href^='javascript:'][href*='app.localhost/save']", text: /Save to Texthyper/
      assert_select "#browsers li[data-browser=safari] a[href='#{Rails.configuration.texthyper.app_store_url}']", text: "Get the app"
    end

    with_stores chrome_web_store_url: "https://chromewebstore.google.com/detail/texthyper", firefox_addon_url: "https://addons.mozilla.org/firefox/addon/texthyper/", safari_extension_url: "https://apps.apple.com/app/texthyper/id6827296855" do
      get "/"
      assert_select "#browsers li[data-browser=chrome] a[href='https://chromewebstore.google.com/detail/texthyper']", text: "Add to Chrome"
      assert_select "#browsers li[data-browser=brave] a[href='https://chromewebstore.google.com/detail/texthyper']", text: "Add to Brave"
      assert_select "#browsers li[data-browser=edge] a[href='https://chromewebstore.google.com/detail/texthyper']", text: "Add to Edge"
      assert_select "#browsers li[data-browser=firefox] a[href='https://addons.mozilla.org/firefox/addon/texthyper/']", text: "Add to Firefox"
      assert_select "#browsers li[data-browser=safari] a[href='https://apps.apple.com/app/texthyper/id6827296855']", text: "Add to Safari"
    end

    with_stores chrome_web_store_url: "https://chromewebstore.google.com/detail/texthyper", edge_addon_url: "https://microsoftedge.microsoft.com/addons/detail/texthyper" do
      get "/"
      assert_select "#browsers li[data-browser=edge] a[href='https://microsoftedge.microsoft.com/addons/detail/texthyper']", text: "Add to Edge"
    end
  end

  test "the marketing page and help link to the Raycast extension once it has a Store page" do
    host! "localhost"
    with_stores raycast_store_url: "https://www.raycast.com/marckohlbrugge/texthyper" do
      get "/"
      assert_select "#browsers a[href='https://www.raycast.com/marckohlbrugge/texthyper']", text: "Raycast"
      get "/help"
      assert_select "#bookmarklet a[href='https://www.raycast.com/marckohlbrugge/texthyper']", text: "Raycast extension"
    end

    with_stores raycast_store_url: nil do
      get "/"
      assert_select "#browsers", text: /Raycast/, count: 0
    end
  end

  test "the marketing page shows the iPhone and iPad app, linking to TestFlight until the App Store listing" do
    host! "localhost"
    with_stores app_store_url: nil do
      get "/"
      assert_select "#iphone-app img[alt^='Texthyper on iPad']"
      assert_select "#iphone-app img[alt^='Texthyper on iPhone']"
      assert_select "#iphone-app source[media='(prefers-color-scheme: dark)']", count: 1
      assert_select "#iphone-app a.button-primary[href='#{Rails.configuration.texthyper.testflight_url}']", text: /Join the TestFlight beta/
    end

    with_stores app_store_url: "https://apps.apple.com/app/texthyper/id6827296855" do
      get "/"
      assert_select "#iphone-app a.button-primary[href='https://apps.apple.com/app/texthyper/id6827296855']", text: /Download on the App Store/
    end
  end

  test "the marketing page says Texthyper is open source once there is a repository to link" do
    host! "localhost"
    with_stores source_url: nil do
      get "/"
      assert_select "main", text: /open source/i, count: 0
      assert_select "#open-source", count: 0
    end

    with_stores source_url: "https://github.com/texthyper/texthyper" do
      get "/"
      assert_select "#hero p", text: /an open source read-it-later app/
      assert_select "#open-source a[href='https://github.com/texthyper/texthyper']", text: /View the code on GitHub/
    end
  end

  test "the marketing page links the Android app once it has a Google Play listing" do
    host! "localhost"
    with_stores play_store_url: nil do
      get "/"
      assert_select "a", text: /Google Play/, count: 0
      assert_select "#iphone-app h2", text: "Your reading list, on iPhone and iPad."
    end

    with_stores play_store_url: "https://play.google.com/store/apps/details?id=com.texthyper.app" do
      get "/"
      assert_select "a[href='https://play.google.com/store/apps/details?id=com.texthyper.app']", count: 1
      assert_select "#iphone-app a", text: /Get it on Google Play/
      assert_select "#iphone-app h2", text: "Your reading list, on every device."
    end
  end

  test "the marketing page carries a large link card with absolute URLs" do
    host! "localhost"
    get "/?ref=x"
    assert_select "title", text: "Texthyper · Build a library of good ideas"
    assert_select "link[rel=canonical][href='http://localhost/']"
    assert_select "meta[property='og:url'][content='http://localhost/']"
    assert_select "meta[property='og:title'][content='Texthyper · Build a library of good ideas']"
    assert_select "meta[property='og:image'][content='http://localhost/og-image-yellow.png']"
    assert_select "meta[property='og:image:width'][content='2400']"
    assert_select "meta[property='og:image:height'][content='1260']"
    assert_select "meta[name='twitter:card'][content='summary_large_image']"
    assert_select "meta[name='twitter:creator'][content='@marckohlbrugge']"
    assert Rails.public_path.join("og-image-yellow.png").exist?

    get "/privacy"
    assert_select "meta[property='og:title'][content='Privacy Policy · Texthyper']"
    assert_select "meta[property='og:url'][content='http://localhost/privacy']"
    assert_select "meta[property='og:description'][content^='What Texthyper stores']"
    assert_select "meta[property='og:image'][content='http://localhost/og-image-yellow.png']"

    get "/mcp"
    assert_select "meta[property='og:image'][content='http://localhost/og-image-mcp.png']"
    assert_select "meta[property='og:image:alt'][content^='Texthyper: Share your ideas with your AI.']"
    assert Rails.public_path.join("og-image-mcp.png").exist?
  end

  test "iMessage's link preview, which claims to be Safari 9, gets the card" do
    host! "localhost"
    get "/", headers: { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_11_1) AppleWebKit/601.2.4 (KHTML, like Gecko) Version/9.0.1 Safari/601.2.4 facebookexternalhit/1.1 Facebot Twitterbot/1.0" }
    assert_response :success
    assert_select "meta[property='og:image']"
  end

  test "the marketing page offers an import, which lands on the library after login" do
    sign_out
    host! "localhost"
    get "/"
    assert_select "section#import h2", text: "Bring your library."
    assert_select "section#import li", text: /Pocket\z/
    assert_select "section#import li img[src*='import-apps/pocket']"
    assert_select "section#import li img", count: css_select("section#import li").size
    assert_select "section#import a[href='http://app.localhost/import']", text: /Import your library/

    host! "app.localhost"
    get "/import"
    follow_redirect!
    assert_redirected_to login_path
  end

  test "help is on the apex, open to everyone, and linked from the footer and settings" do
    sign_out
    host! "localhost"
    get "/"
    assert_select "footer a[href='/help']", text: "Help"
    assert_select "a[href='/help#bookmarklet']"

    get "/help"
    assert_response :success
    assert_select "h1", text: "Help"
    assert_select "#bookmarklet a[href^='javascript:'][href*='http://app.localhost/save?url=']", text: /Save to Texthyper/
    assert_select "#bookmarklet input[value^='javascript:']"
    assert_select "#shortcuts kbd", text: "?"
    assert_select "#import dt", text: "Instapaper"
    assert_select "#import a[href='http://app.localhost/settings/library#import']"
    assert_select "#api a[href='/docs/api']"
    assert_select "#api a[href='/mcp']"
    assert_select "#delete-account a[href='http://app.localhost/settings#delete_account']"

    host! "app.localhost"
    sign_in_as @user
    get settings_account_path
    assert_select "nav a[href='http://localhost/help']", text: "Help"
    assert_select "#api_tokens a[href='http://localhost/docs/api']"
  end

  test "the app is on its subdomain" do
    get root_path
    assert_response :success
    assert_select "h1", text: /Home/
  end

  test "notes lists highlights by article" do
    get notes_path
    assert_response :success
    assert_select "section#notes_article_#{articles(:emerson).id} li", count: 2
    assert_select "li#highlight_#{highlights(:others_highlight).id}", count: 0

    get notes_path(q: "sentiment")
    assert_select "li[data-highlight-id]", count: 1
  end

  test "search finds text with snippets" do
    get search_path(q: "sentiment")
    assert_response :success
    assert_select "article#article_#{articles(:emerson).id} mark", text: /sentiment/i

    get search_path(q: "zzzz-nothing")
    assert_select "#articles", text: /Nothing matches/

    get search_path
    assert_response :success
  end

  test "settings page" do
    get settings_account_path
    assert_response :success
    assert_select "#api_tokens li", count: 1
    assert_select "#mcp pre", text: /"url": "http:\/\/app.localhost\/mcp".*Bearer th_YOUR_TOKEN/m
    assert_select "a[href^='javascript:']"
  end

  test "change email address" do
    patch settings_account_path, params: { user: { email_address: "x@example.com" } }
    assert_redirected_to settings_account_path
    assert_equal "x@example.com", @user.reload.email_address

    patch settings_account_path, params: { user: { email_address: "other@example.com" } }
    assert_redirected_to settings_account_path
    assert_equal "x@example.com", @user.reload.email_address
  end

  test "appearance saves preferences" do
    patch settings_appearance_path, params: { appearance: { theme: "sepia", font_size: 9, condensed: "1" } }, as: :json
    assert_response :success
    assert_equal "sepia", @user.reload.theme
    assert_equal 7, @user.font_size
    assert @user.condensed
  end

  test "api tokens are created and revoked" do
    assert_difference -> { @user.api_tokens.count } do
      post settings_api_tokens_path, params: { api_token: { device_name: "Extension" } }
    end
    assert_redirected_to settings_account_path
    follow_redirect!
    assert_select "input[value^='th_']"
    assert_select "#mcp pre", text: /Bearer th_(?!YOUR_TOKEN)/

    assert_difference -> { @user.api_tokens.count }, -1 do
      delete settings_api_token_path(api_tokens(:marc_iphone))
    end
  end

  test "folders are created, renamed and deleted" do
    post folders_path, params: { folder: { name: "Later" } }
    folder = @user.folders.find_by(name: "Later")
    assert_redirected_to folder_path(folder)

    patch folder_path(folder), params: { folder: { name: "Much later" } }
    assert_equal "Much later", folder.reload.name

    delete folder_path(folders(:startups))
    assert_redirected_to root_path
    assert_nil articles(:emerson).reload.folder
  end

  test "changing a folder from another page returns to that page" do
    patch folder_path(folders(:video)), params: { folder: { name: "Watch" }, return_to: liked_path }
    assert_redirected_to liked_path

    delete folder_path(folders(:video)), params: { return_to: "https://example.com/" }
    assert_redirected_to root_path
  end

  test "deleting a tag" do
    delete tag_path("management")
    assert_redirected_to root_path
    assert_nil @user.tags.find_by(name: "management")

    delete tag_path("longreads"), params: { return_to: liked_path }
    assert_redirected_to liked_path
  end

  test "delete account needs the address typed back" do
    delete settings_account_path, params: { confirmation: "someone@else.com" }
    assert_redirected_to settings_account_path
    assert User.exists?(@user.id)

    perform_enqueued_jobs only: DestroyUserJob do
      delete settings_account_path, params: { confirmation: " Marc@example.com " }
    end
    assert_redirected_to login_path
    assert_nil User.find_by(id: @user.id)
  end

  test "the homepage describes the app and its company as structured data, and shares an X image" do
    host! "localhost"
    get "/"
    graph = JSON.parse(css_select("script[type='application/ld+json']").first.text)["@graph"]
    organization, application = graph
    assert_equal "Killbridge Ventures Pte. Ltd.", organization["legalName"]
    assert_includes organization["sameAs"], Rails.configuration.texthyper.source_url
    assert_equal "SoftwareApplication", application["@type"]
    assert_equal "0", application.dig("offers", "price")
    assert_equal organization["@id"], application.dig("publisher", "@id")
    assert_select "meta[name='twitter:image'][content='http://localhost/og-image-yellow.png']"
  end

  test "llms.txt sums up the site for AI assistants, with links to the docs" do
    host! "localhost"
    get "/llms.txt"
    assert_response :success
    assert_equal "text/plain", response.media_type
    assert_match(/\A# Texthyper\n\n> /, response.body)
    assert_includes response.body, "(http://localhost/mcp)"
    assert_includes response.body, "(http://localhost/docs/api)"
    assert_includes response.body, "(http://localhost/alternatives/pocket)"
    assert_includes response.body, "http://app.localhost/mcp"
  end

  private
    def with_stores(**links)
      original = Rails.configuration.texthyper
      Rails.configuration.texthyper = original.merge(links)
      yield
    ensure
      Rails.configuration.texthyper = original
    end
  test "the API reference is a public page on the apex, drawn from the OpenAPI document" do
    host! "localhost"
    get api_docs_path
    assert_response :success
    assert_equal "/docs/api", api_docs_path
    assert_select "title", text: "API reference: save, read and highlight · Texthyper"
    assert_select "#reference[data-spec='/api/v1/openapi.yml']"
    assert_select "script[src*='@scalar/api-reference@']"
    assert_select "h1", count: 1, text: "Texthyper API reference"
  end

  test "the extension's link to Texthyper New Tab goes to its listing, or to help until there is one" do
    host! "localhost"
    get "/new-tab"
    assert_redirected_to Rails.configuration.texthyper.chrome_new_tab_url

    Rails.configuration.texthyper.stub(:chrome_new_tab_url, nil) do
      get "/new-tab"
    end
    assert_redirected_to "http://localhost/help"
  end
end
