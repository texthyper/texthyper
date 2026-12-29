require "test_helper"

class ShelvesTest < ActionDispatch::IntegrationTest
  setup do
    host! "localhost"
    @shelf = Shelf.find("tibo_maker", "founder-essays")
    @user = User.create!(email_address: "shelf@example.com")
  end

  test "a shelf shows its covers, credits its curator and has its own link card" do
    get "/@tibo_maker/shelves/founder-essays"
    assert_response :success
    assert_select "h1", text: @shelf.title
    assert_select "li img", count: 24
    assert_select "main form[data-turbo=false]", count: 25
    assert_select "a[href='https://x.com/tibo_maker']", text: "Tibo @tibo_maker"
    assert_select "a[href=?]", @shelf.curator.source_url
    assert_select "meta[property='og:image'][content$='/og-image-shelf-founder-essays.png']"
    assert_select "meta[name=description][content=?]", @shelf.description
  end

  test "an unknown shelf or article is not found" do
    [ "/@tibo_maker/shelves/nope", "/@someone_else/shelves/founder-essays" ].each do |path|
      get path
      assert_response :not_found
    end
    post shelf_addition_path(@shelf.username, @shelf), params: { item: "nope" }
    assert_response :not_found
  end

  test "Add all puts the shelf in the reader's library" do
    sign_in_as @user
    assert_difference -> { @user.articles.count }, 24 do
      post shelf_addition_path(@shelf.username, @shelf)
    end
    assert_redirected_to shelf_path(@shelf.username, @shelf)
    follow_redirect!
    assert_select "p", text: /All 24 are in your library/
    assert_select "form", count: 0
  end

  test "one article can be added by itself" do
    sign_in_as @user
    post shelf_addition_path(@shelf.username, @shelf), params: { item: "founder-mode" }
    assert_equal [ "https://paulgraham.com/foundermode.html" ], @user.articles.pluck(:url)
    follow_redirect!
    assert_select "turbo-frame#add-founder-mode", text: /Added/
    assert_select "input[name=item]", count: 23
  end

  test "a visitor logs in first, and the shelf is added once they have" do
    assert_no_difference(-> { Article.count }) { post shelf_addition_path(@shelf.username, @shelf) }
    assert_redirected_to "http://app.localhost/@tibo_maker/shelves/founder-essays/addition/new"

    follow_redirect!
    assert_redirected_to "http://app.localhost/login"
    post "http://app.localhost/login", params: { email_address: @user.email_address }
    code = LoginCode.generate_for(@user)
    post "http://app.localhost/login/code", params: { code: }
    assert_redirected_to "http://app.localhost/@tibo_maker/shelves/founder-essays/addition/new"
    assert_difference(-> { @user.articles.count }, 24) { follow_redirect! }
    assert_redirected_to "http://app.localhost/"
    assert_equal "Added 24 articles to your library.", flash[:notice]

    get "http://app.localhost/@tibo_maker/shelves/founder-essays/addition/new"
    assert_equal "All 24 were already in your library.", flash[:notice]
  end

  test "the login email's link adds the shelf too, in a browser that knows nothing of it" do
    post shelf_addition_path(@shelf.username, @shelf), params: { item: "founder-mode" }
    follow_redirect!
    perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { post "http://app.localhost/login", params: { email_address: @user.email_address } }
    link = Nokogiri::HTML(ActionMailer::Base.deliveries.last.html_part.body.to_s).at_css("a[href*='/login/link']")["href"]

    reset!
    host! "app.localhost"
    query = Rack::Utils.parse_query(URI(link).query)
    get login_link_path(query)
    assert_select "input[name=then][value=?]", "/@tibo_maker/shelves/founder-essays/addition/new?item=founder-mode"
    patch login_link_path, params: query
    assert_redirected_to "/@tibo_maker/shelves/founder-essays/addition/new?item=founder-mode"
    follow_redirect!
    assert_equal [ "https://paulgraham.com/foundermode.html" ], @user.articles.pluck(:url)
  end

  test "the login link leads nowhere but to a shelf" do
    host! "app.localhost"
    [ "https://evil.example/@a/shelves/b/addition/new", "//evil.example", "/settings", "/@a/shelves/b/addition/new\n//evil.example" ].each do |elsewhere|
      patch login_link_path, params: { sid: @user.generate_token_for(:sign_in), then: elsewhere }
      assert_redirected_to root_url
    end
  end

  test "someone logged out since the page loaded is offered to log in" do
    post shelf_addition_path(@shelf.username, @shelf), params: { item: "founder-mode" }, headers: { "Turbo-Frame" => "add-founder-mode" }
    assert_response :unauthorized
    assert_select "turbo-frame#add-founder-mode a[href=?]", "http://app.localhost/@tibo_maker/shelves/founder-essays/addition/new?item=founder-mode", text: "Log in to add"
  end

  test "the sitemap and llms.txt list the shelves" do
    get "/sitemap.xml"
    assert_match shelf_url(@shelf.username, @shelf), response.body
    get "/llms.txt"
    assert_match shelf_url(@shelf.username, @shelf), response.body
  end
end
