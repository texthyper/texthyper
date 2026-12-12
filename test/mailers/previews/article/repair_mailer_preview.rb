# Preview at http://localhost:3000/rails/mailers/article/repair_mailer
class Article::RepairMailerPreview < ActionMailer::Preview
  def fixed_one
    article = Article.where(status: "ready").first
    Article::RepairMailer.with(user: article.user, articles: [ article ]).fixed
  end

  def fixed_several
    articles = Article.where(status: "ready").limit(3).to_a
    Article::RepairMailer.with(user: articles.first.user, articles: articles).fixed
  end
end
