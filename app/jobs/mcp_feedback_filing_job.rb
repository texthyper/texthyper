class McpFeedbackFilingJob < ApplicationJob
  queue_as :default

  discard_on ActiveJob::DeserializationError
  retry_on Linear::Error, Faraday::Error, wait: :polynomially_longer, attempts: 5

  def perform(feedback)
    feedback.file
  end
end
