class ExportJob < ApplicationJob
  queue_as :default

  discard_on ActiveJob::DeserializationError

  def perform(export)
    export.build
  end
end
