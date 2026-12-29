require "test_helper"

class ShelfTest < ActiveSupport::TestCase
  test "every shelf has the images its page shows, and URLs a saved article keeps" do
    Shelf.all.each do |shelf|
      images = Rails.root.join("app/assets/images")
      assert_path_exists images.join(shelf.curator.avatar)
      assert_path_exists Rails.public_path.join("og-image-shelf-#{shelf.slug}.png")
      shelf.items.each do |item|
        assert_path_exists images.join(shelf.cover_path(item))
        assert_equal item.url, Article.normalize_url(item.url)
      end
      assert_equal shelf.items.size, shelf.items.map(&:slug).uniq.size
    end
  end

  test "adding a shelf puts its articles on Home in the shelf's order" do
    user = User.create!(email_address: "shelf@example.com")
    shelf = Shelf.find("tibo_maker", "founder-essays")

    assert_difference -> { user.articles.count }, 24 do
      assert_enqueued_jobs(24, only: ArticleExtractionJob) { shelf.add_to(user) }
    end
    assert_equal shelf.items.map(&:url), user.articles.sorted("newest").pluck(:url)
    assert_equal [ [ "shelf", "founder-essays" ] ], user.articles.distinct.pluck(:saved_via, :saved_via_app)
  end

  test "an article another request adds at the same moment is no error" do
    user = User.create!(email_address: "shelf@example.com")
    shelf = Shelf.find("tibo_maker", "founder-essays")
    article = Article.save_url(user, url: shelf.items.first.url)

    Article.stub(:save_url, ->(*, **) { raise ActiveRecord::RecordNotUnique }) do
      assert_empty shelf.add_to(user, items: shelf.items.first(1))
    end
    assert_equal [ article ], user.articles.to_a
  end

  test "a shelf's page is fetched once for everyone, any other page each time" do
    cache = ActiveSupport::Cache::MemoryStore.new
    fetches = 0
    Rails.stub(:cache, cache) do
      2.times { Shelf.cache_page(Shelf.all.first.items.first.url) { fetches += 1 } }
      assert_equal 1, fetches
      2.times { Shelf.cache_page("https://example.com/") { fetches += 1 } }
      assert_equal 3, fetches
    end
  end

  test "dropping an article's stored page fetches the shelf's page anew" do
    user = User.create!(email_address: "shelf@example.com")
    article = Article.save_url(user, url: Shelf.all.first.items.first.url, html: "<p>A cookie wall</p>")
    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new) do
      Shelf.cache_page(article.url) { "A cookie wall" }
      article.update!(original_html: nil)
      assert_equal "The essay", Shelf.cache_page(article.url) { "The essay" }
    end
  end

  test "adding again leaves what the reader already has alone" do
    user = User.create!(email_address: "shelf@example.com")
    shelf = Shelf.find("tibo_maker", "founder-essays")
    article = Article.save_url(user, url: shelf.items.second.url, via: "web")
    article.archive

    assert_equal 23, shelf.add_to(user).size
    assert_empty shelf.add_to(user)
    assert_equal 24, user.articles.count
    assert article.reload.archived?
    assert_equal "web", article.saved_via
    assert_equal shelf.items, shelf.items_saved_by(user)
  end
end
