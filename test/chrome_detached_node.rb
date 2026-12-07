# Chrome 158 reports an element that left the document mid-query (Turbo
# swapping in a new body after a form submission) as an unknown inspector
# error, "Node with given id does not belong to the document", instead of a
# stale element. Capybara retries stale elements while it waits but raises
# unknown errors at once, so an assertion polling during the swap fails.
# Report it as the stale element it is.
module ChromeDetachedNodeAsStale
  def execute(...)
    super
  rescue Selenium::WebDriver::Error::UnknownError => error
    raise unless error.message.include?("does not belong to the document")

    raise Selenium::WebDriver::Error::StaleElementReferenceError, error.message
  end
end

Selenium::WebDriver::Remote::Bridge.prepend(ChromeDetachedNodeAsStale)
