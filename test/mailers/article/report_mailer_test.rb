require "test_helper"

class Article::ReportMailerTest < ActionMailer::TestCase
  test "thanks the reader with a link to the article as it reads now" do
    article = articles(:emerson)
    email = Article::ReportMailer.with(article: article).fixed

    assert_equal [ "marc@example.com" ], email.to
    assert_equal "Fixed: Self-Reliance (From Essays, First Series)", email.subject
    [ email.html_part, email.text_part ].each do |part|
      assert_includes part.body.to_s, "http://app.localhost/articles/#{article.id}"
      assert_includes part.body.to_s, "Self-Reliance"
    end
  end
end
