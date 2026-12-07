class ArticleExtractionJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: ->(article) { article }

  discard_on ActiveJob::DeserializationError
  retry_on Article::Wayback::Busy, wait: 3.minutes, attempts: 10 do |job, error|
    job.arguments.first.update!(status: "failed", error_message: error.message.truncate(255))
  end

  # An article can have two jobs, an import's and a later save's or retry's;
  # whichever comes second has nothing left to do. A retry after a fix to
  # what a reader reported thanks them (Article::Report.resolve).
  def perform(article)
    return unless article.pending?

    Article::Extraction.new(article).run
    article.reports.thank
  end
end
