# The articles a fix should have mended, beyond the one that was reported
# or noticed: after deploying a fix, scan for every article with the same
# fault (same domain, same failure, same empty page), extract each again,
# and tell each owner once, in one email, which of theirs came out better.
#
#   Article::Repair.start("TXT-120", Article.where(domain: "open.substack.com", word_count: 0), refetch: true)
#
# fix names the fix (its Linear issue, or a short slug) and makes running it
# again safe: an article already caught for that fix is skipped. refetch
# drops the stored page first, for a fix in fetching; a page an app sent
# (original_source "client") is kept, since the server may not be able to
# fetch it, and so is a starter article's text (User::StarterArticles). An article with an open reader report is left to the report,
# which thanks its reader.
class Article::Repair < ApplicationRecord
  belongs_to :article
  belongs_to :user

  scope :unsettled, -> { where(settled_at: nil) }

  def self.start(fix, articles, refetch: false)
    articles.where.not(id: Article::Report.where(thanked_at: nil).select(:article_id))
      .where.not(id: where(fix: fix).select(:article_id))
      .find_each.map do |article|
        create!(fix: fix, article: article, user_id: article.user_id, prior_status: article.status, prior_content_digest: article.content_digest)
        article.update!(original_html: nil, original_source: nil) if refetch && !article.original_source.in?(%w[ client starter ])
        article.retry_extraction(pace: :bulk)
        article
      end
  end

  # Run after each extraction of the article (ArticleExtractionJob). Once
  # every article a fix caught for a user has been extracted, the user gets
  # one email with those that came out ready and different, or none if no
  # article did.
  def settle
    update!(settled_at: Time.current, improved: improved_now?)
    notify_owner
  end

  def improved_now?
    article.ready? && (prior_status != "ready" || prior_content_digest != article.content_digest)
  end

  def notify_owner
    user.with_lock do
      batch = Article::Repair.where(fix: fix, user_id: user_id)
      next if batch.unsettled.exists?

      improved = batch.where(improved: true, notified_at: nil)
      articles = improved.includes(:article).map(&:article)
      next if articles.empty?

      improved.update_all(notified_at: Time.current)
      Article::RepairMailer.with(user: user, articles: articles).fixed.deliver_later
    end
  end
end
