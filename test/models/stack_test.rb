require "test_helper"

class StackTest < ActiveSupport::TestCase
  test "every stack has the images its page shows, and URLs a saved article keeps" do
    Stack.all.each do |stack|
      images = Rails.root.join("app/assets/images")
      assert_path_exists images.join(stack.curator.avatar)
      assert_path_exists Rails.public_path.join("og-image-stack-#{stack.slug}.png")
      stack.items.each do |item|
        [ true, false ].each do |wide|
          assert_path_exists images.join(stack.title_image(item, wide:))
          assert stack.title_image_size(item, wide:).all?(&:positive?)
        end
        assert_operator item.thickness, :>, 0
        assert_equal item.url, Article.normalize_url(item.url)
      end
      assert_equal stack.items.size, stack.items.map(&:slug).uniq.size
    end
  end

  test "adding a stack puts its articles on Home in the stack's order" do
    user = User.create!(email_address: "stack@example.com")
    stack = Stack.find("tibo_maker", "founder-essays")

    assert_difference -> { user.articles.count }, 24 do
      assert_enqueued_jobs(24, only: ArticleExtractionJob) { stack.add_to(user) }
    end
    assert_equal stack.items.map(&:url), user.articles.sorted("newest").pluck(:url)
    assert_equal [ [ "stack", "founder-essays" ] ], user.articles.distinct.pluck(:saved_via, :saved_via_app)
  end

  test "a whole stack goes in a folder of its own, one article doesn't" do
    user = User.create!(email_address: "stack@example.com")
    stack = Stack.find("tibo_maker", "founder-essays")

    stack.add_to(user, items: stack.items.first(1))
    assert_empty user.folders

    filed = Article.save_url(user, url: stack.items.second.url, folder: user.folders.create!(name: "Mine"))
    stack.add_to(user)
    assert_equal 22, stack.folder_of(user).articles.count
    assert_equal "Mine", filed.reload.folder.name
    assert_nil user.articles.find_by!(url: stack.items.first.url).folder

    assert_no_difference(-> { user.folders.count }) { stack.add_to(user) }
  end

  test "an article another request adds at the same moment is no error" do
    user = User.create!(email_address: "stack@example.com")
    stack = Stack.find("tibo_maker", "founder-essays")
    article = Article.save_url(user, url: stack.items.first.url)

    Article.stub(:save_url, ->(*, **) { raise ActiveRecord::RecordNotUnique }) do
      assert_empty stack.add_to(user, items: stack.items.first(1))
    end
    assert_equal [ article ], user.articles.to_a
  end

  test "a stack's page is fetched once for everyone, any other page each time" do
    cache = ActiveSupport::Cache::MemoryStore.new
    fetches = 0
    Rails.stub(:cache, cache) do
      2.times { Stack.cache_page(Stack.all.first.items.first.url) { fetches += 1 } }
      assert_equal 1, fetches
      2.times { Stack.cache_page("https://example.com/") { fetches += 1 } }
      assert_equal 3, fetches
    end
  end

  test "dropping an article's stored page fetches the stack's page anew" do
    user = User.create!(email_address: "stack@example.com")
    article = Article.save_url(user, url: Stack.all.first.items.first.url, html: "<p>A cookie wall</p>")
    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new) do
      Stack.cache_page(article.url) { "A cookie wall" }
      article.update!(original_html: nil)
      assert_equal "The essay", Stack.cache_page(article.url) { "The essay" }
    end
  end

  test "adding again leaves what the reader already has alone" do
    user = User.create!(email_address: "stack@example.com")
    stack = Stack.find("tibo_maker", "founder-essays")
    article = Article.save_url(user, url: stack.items.second.url, via: "web")
    article.archive

    assert_equal 23, stack.add_to(user).size
    assert_empty stack.add_to(user)
    assert_equal 24, user.articles.count
    assert article.reload.archived?
    assert_equal "web", article.saved_via
    assert_equal stack.items, stack.items_saved_by(user)
  end
end
