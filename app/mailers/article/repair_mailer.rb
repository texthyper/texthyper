# Tells a reader that articles of theirs we found broken after a fix are
# saved again, one email per fix (Article::Repair).
class Article::RepairMailer < ApplicationMailer
  SHOWN = 10

  def fixed
    @articles = params[:articles]
    @shown = @articles.first(SHOWN)
    @urls = @shown.to_h { [ it, article_url(it, subdomain: "app") ] }
    subject = @articles.one? ? "Fixed: #{@articles.first.display_title.truncate(80)}" : "We fixed #{@articles.size} articles in your library"

    mail to: params[:user].email_address, subject: subject
  end
end
