require "test_helper"

class Article::RepairMailerTest < ActionMailer::TestCase
  test "one article: its title in the subject and a link to it" do
    article = articles(:emerson)
    email = Article::RepairMailer.with(user: users(:marc), articles: [ article ]).fixed

    assert_equal [ "marc@example.com" ], email.to
    assert_equal "Fixed: Self-Reliance (From Essays, First Series)", email.subject
    [ email.html_part, email.text_part ].each do |part|
      assert_includes part.body.to_s, "http://app.localhost/articles/#{article.id}"
      assert_includes part.body.to_s, "We fixed an article you saved"
    end
  end

  test "several articles: one email listing them" do
    articles = [ articles(:emerson), articles(:stevenson) ] * 6
    email = Article::RepairMailer.with(user: users(:marc), articles: articles).fixed

    assert_equal "We fixed 12 articles in your library", email.subject
    assert_includes email.text_part.body.to_s, "And 2 more."
  end
end
