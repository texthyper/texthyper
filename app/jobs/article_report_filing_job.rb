# One at a time per domain, so two reports arriving together comment on
# one issue rather than open two.
class ArticleReportFilingJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: ->(report) { "article_report_filing/#{report.domain}" }

  discard_on ActiveJob::DeserializationError
  retry_on Linear::Error, Faraday::Error, wait: :polynomially_longer, attempts: 5

  def perform(report)
    report.file
  end
end
