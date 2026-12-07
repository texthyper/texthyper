# Preview at http://localhost:3000/rails/mailers/article/report_mailer
class Article::ReportMailerPreview < ActionMailer::Preview
  def fixed
    Article::ReportMailer.with(article: Article.where(status: "ready").first).fixed
  end
end
