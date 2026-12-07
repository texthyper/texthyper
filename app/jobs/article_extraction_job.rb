class ArticleExtractionJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: ->(article) { article }

  discard_on ActiveJob::DeserializationError
  retry_on Article::Wayback::Busy, wait: 3.minutes, attempts: 10 do |job, error|
    job.arguments.first.update!(status: "failed", error_message: error.message.truncate(255))
  end

  # An article can have two jobs, an import's and a later save's or retry's;
  # whichever comes second has nothing left to do.
  def perform(article)
    Article::Extraction.new(article).run if article.pending?
  end
end
