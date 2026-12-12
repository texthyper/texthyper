# The marketing page, at the apex (texthyper.com) for everyone; the app is
# on app.texthyper.com. With a session the page offers "Open app". The
# privacy policy, terms and the MCP setup page live next to it, also on the
# apex only.
class PagesController < ApplicationController
  allow_unauthenticated_access
  skip_forgery_protection only: :not_found
  layout "marketing"

  def home
  end

  def privacy
  end

  def terms
  end

  def mcp
  end

  # The API reference: docs/openapi.yml, drawn by Scalar.
  def api
  end

  # What a new user looks for: the bookmarklet, the keyboard map, how to
  # bring a library over, the API.
  def help
  end

  # A summary of the site for AI assistants (llmstxt.org).
  def llms
    render formats: :text
  end

  # Any apex address that is neither a page here nor one the app serves.
  def not_found
    render formats: :html, status: :not_found
  end
end
