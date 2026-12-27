class StarterArticlesJob < ApplicationJob
  # Right behind the login email, so they are there by the time it's opened.
  queue_with_priority 1

  discard_on ActiveJob::DeserializationError

  def perform(user)
    user.add_starter_articles
  end
end
