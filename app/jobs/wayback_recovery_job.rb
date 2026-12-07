# Recovers a user's failed articles from the Wayback Machine one at a time,
# newest first, so a whole library never bursts at it. Each run handles one
# article and schedules the next; after, the last article's [saved_at, id],
# keeps every article to one attempt. While the Wayback Machine is busy it
# waits out the pause and tries the same article again, but a refused
# connection means its firewall blocked us, and the run stops there.
# Starting it again picks up from the newest article still worth trying.
class WaybackRecoveryJob < ApplicationJob
  GAP = 5.seconds

  queue_as :default
  limits_concurrency to: 1, key: "wayback_recovery"
  discard_on ActiveJob::DeserializationError

  def perform(user, after = nil)
    article = next_article(user, after)
    return Rails.logger.info("Wayback recovery finished for user #{user.id}") unless article
    Article::Extraction.new(article, wayback_only: true).run
    self.class.set(wait: GAP).perform_later(user, [ article.saved_at, article.id ])
  rescue Article::Wayback::Blocked
    Rails.logger.warn("Wayback recovery stopped for user #{user.id}: the Wayback Machine refused the connection")
  rescue Article::Wayback::Busy
    self.class.set(wait: Article::Wayback::PAUSE + 1.minute).perform_later(user, after)
  end

  private
    def next_article(user, after)
      scope = user.articles.where(status: "failed").order(saved_at: :desc, id: :desc)
      loop do
        batch = (after ? scope.where("(saved_at, id) < (?, ?)", *after) : scope).limit(100).to_a
        return if batch.empty?
        found = batch.find(&:wayback_worth_trying?)
        return found if found
        after = [ batch.last.saved_at, batch.last.id ]
      end
    end
end
