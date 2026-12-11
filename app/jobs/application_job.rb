class ApplicationJob < ActiveJob::Base
  # Behind mail (priority 0), so a login code is sent with the next free
  # thread instead of waiting out an import's backlog of extractions.
  queue_with_priority 10

  # Automatically retry jobs that encountered a deadlock
  # retry_on ActiveRecord::Deadlocked

  # Most jobs are safe to ignore if the underlying records are no longer available
  # discard_on ActiveJob::DeserializationError
end
