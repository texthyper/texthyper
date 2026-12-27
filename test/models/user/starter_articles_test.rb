require "test_helper"

class User::StarterArticlesTest < ActiveSupport::TestCase
  setup do
    perform_enqueued_jobs(only: StarterArticlesJob) { @user = User.create!(email_address: "new@example.com") }
  end

  test "a new account starts with the welcome on top and two essays, ready to read" do
    articles = @user.articles.sorted("newest")

    assert_equal [ "Welcome to Texthyper", "Reading", "Self-Reliance" ], articles.map(&:title)
    assert articles.all? { |article| article.ready? && article.starter? && article.excerpt.present? && article.content_version.present? }
    assert_operator articles.second.word_count, :>, 3_500
    assert_operator articles.third.word_count, :>, 10_000
  end

  test "the job can run twice" do
    assert_no_difference(-> { @user.articles.count }) { @user.add_starter_articles }
  end

  test "they are not saves, until someone saves one themselves" do
    assert_empty @user.articles.saved_by_reader

    saved = Article.save_url(@user, url: "https://example.com/mine", via: "web")
    from_before_saved_via = @user.articles.create!(url: "https://example.com/old")
    assert_equal [ saved, from_before_saved_via ].sort_by(&:id), @user.articles.saved_by_reader.sort_by(&:id)

    reading = @user.articles.find_by!(title: "Reading")
    assert_equal reading, Article.save_url(@user, url: reading.url, via: "chrome_extension")
    assert_equal "chrome_extension", reading.reload.saved_via
  end

  test "extracting one again reads the bundled text, not the page at its address, also once saved by the reader" do
    welcome = @user.articles.find_by!(title: "Welcome to Texthyper")
    content = welcome.content_html
    welcome.update_columns(content_html: "<p>Old</p>", saved_via: "web")

    perform_enqueued_jobs(only: ArticleExtractionJob) { welcome.retry_extraction }

    assert welcome.reload.ready?
    assert_equal content, welcome.content_html
    assert_equal "Welcome to Texthyper", welcome.title
  end

  test "they can be deleted" do
    assert_difference(-> { @user.deletions.count }, 3) { @user.articles.destroy_all }
  end

  test "the API says which ones they are" do
    assert_equal [ true ], @user.articles.map { |article| article.as_json[:starter] }.uniq
    assert_equal false, articles(:emerson).as_json[:starter]
  end
end
