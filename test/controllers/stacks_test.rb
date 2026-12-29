require "test_helper"

class StacksTest < ActionDispatch::IntegrationTest
  setup do
    host! "localhost"
    @stack = Stack.find("tibo_maker", "founder-essays")
    @user = User.create!(email_address: "stack@example.com")
  end

  test "a stack shows its covers, credits its curator and has its own link card" do
    get "/@tibo_maker/stacks/founder-essays"
    assert_response :success
    assert_select "h1", text: @stack.title
    assert_select "li .stack-title", count: 24
    assert_select "li .stack-face-serif", text: "The Struggle"
    assert_select "main form[data-turbo=false]", count: 25
    assert_select "a[href='https://x.com/tibo_maker']", text: "Tibo @tibo_maker"
    assert_select "a[href=?]", @stack.curator.source_url
    assert_select "meta[property='og:image'][content$='/og-image-stack-founder-essays.png']"
    assert_select "meta[name=description][content=?]", @stack.description
  end

  test "the first stack's old address leads to it" do
    get "/@tibo_maker/shelves/founder-essays"
    assert_redirected_to "/@tibo_maker/stacks/founder-essays"
  end

  test "an unknown stack or article is not found" do
    [ "/@tibo_maker/stacks/nope", "/@someone_else/stacks/founder-essays" ].each do |path|
      get path
      assert_response :not_found
    end
    post stack_addition_path(@stack.username, @stack), params: { item: "nope" }
    assert_response :not_found
  end

  test "Add all puts the stack in the reader's library" do
    sign_in_as @user
    assert_difference -> { @user.articles.count }, 24 do
      post stack_addition_path(@stack.username, @stack)
    end
    assert_redirected_to stack_path(@stack.username, @stack)
    follow_redirect!
    assert_select "p", text: /All 24 are in your library, in the folder Founder essays/
    assert_select "a[href=?]", folder_url(@user.folders.sole, host: "app.localhost"), text: "Open the folder"
    assert_select "form", count: 0
  end

  test "one article can be added by itself" do
    sign_in_as @user
    post stack_addition_path(@stack.username, @stack), params: { item: "founder-mode" }
    assert_equal [ "https://paulgraham.com/foundermode.html" ], @user.articles.pluck(:url)
    follow_redirect!
    assert_select "turbo-frame#add-founder-mode", text: /Added/
    assert_select "input[name=item]", count: 23
  end

  test "a visitor logs in first, and the stack is added once they have" do
    assert_no_difference(-> { Article.count }) { post stack_addition_path(@stack.username, @stack) }
    assert_redirected_to "http://app.localhost/@tibo_maker/stacks/founder-essays/addition/new"

    follow_redirect!
    assert_redirected_to "http://app.localhost/login"
    post "http://app.localhost/login", params: { email_address: @user.email_address }
    code = LoginCode.generate_for(@user)
    post "http://app.localhost/login/code", params: { code: }
    assert_redirected_to "http://app.localhost/@tibo_maker/stacks/founder-essays/addition/new"
    assert_difference(-> { @user.articles.count }, 24) { follow_redirect! }
    assert_redirected_to "http://app.localhost/"
    assert_equal "Added 24 articles to your library, in the folder Founder essays.", flash[:notice]

    get "http://app.localhost/@tibo_maker/stacks/founder-essays/addition/new"
    assert_equal "All 24 were already in your library.", flash[:notice]
  end

  test "the login email's link adds the stack too, in a browser that knows nothing of it" do
    post stack_addition_path(@stack.username, @stack), params: { item: "founder-mode" }
    follow_redirect!
    perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { post "http://app.localhost/login", params: { email_address: @user.email_address } }
    link = Nokogiri::HTML(ActionMailer::Base.deliveries.last.html_part.body.to_s).at_css("a[href*='/login/link']")["href"]

    reset!
    host! "app.localhost"
    query = Rack::Utils.parse_query(URI(link).query)
    get login_link_path(query)
    assert_select "input[name=then][value=?]", "/@tibo_maker/stacks/founder-essays/addition/new?item=founder-mode"
    patch login_link_path, params: query
    assert_redirected_to "/@tibo_maker/stacks/founder-essays/addition/new?item=founder-mode"
    follow_redirect!
    assert_equal [ "https://paulgraham.com/foundermode.html" ], @user.articles.pluck(:url)
  end

  test "the login link leads nowhere but to a stack" do
    host! "app.localhost"
    [ "https://evil.example/@a/stacks/b/addition/new", "//evil.example", "/settings", "/@a/stacks/b/addition/new\n//evil.example" ].each do |elsewhere|
      patch login_link_path, params: { sid: @user.generate_token_for(:sign_in), then: elsewhere }
      assert_redirected_to root_url
    end
  end

  test "someone logged out since the page loaded is offered to log in" do
    post stack_addition_path(@stack.username, @stack), params: { item: "founder-mode" }, headers: { "Turbo-Frame" => "add-founder-mode" }
    assert_response :unauthorized
    assert_select "turbo-frame#add-founder-mode a[href=?]", "http://app.localhost/@tibo_maker/stacks/founder-essays/addition/new?item=founder-mode", text: "Log in to add"
  end

  test "the sitemap and llms.txt list the stacks" do
    get "/sitemap.xml"
    assert_match stack_url(@stack.username, @stack), response.body
    get "/llms.txt"
    assert_match stack_url(@stack.username, @stack), response.body
  end
end
