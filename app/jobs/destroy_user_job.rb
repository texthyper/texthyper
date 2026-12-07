class DestroyUserJob < ApplicationJob
  queue_as :default

  discard_on ActiveJob::DeserializationError

  def perform(user)
    user.destroy
  end
end
