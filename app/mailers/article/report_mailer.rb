# Tells a reader the problem they reported with an article is fixed, with
# a link to the article as it reads now (Article::Report.thank).
class Article::ReportMailer < ApplicationMailer
  def fixed
    @article = params[:article]
    @url = article_url(@article, subdomain: "app")

    mail to: @article.user.email_address, subject: "Fixed: #{@article.display_title.truncate(80)}"
  end
end
