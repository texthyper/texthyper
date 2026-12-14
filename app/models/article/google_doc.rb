# A Google Doc. Its editor draws the text on a canvas, so the page a link
# opens (or the extension sends) holds only the ruler, the menus and a
# screen-reader notice. The same document's /mobilebasic view is plain HTML
# with the whole text and its images, so that is the page Texthyper reads.
# A Doc that isn't shared publicly answers 401 there. Any other page that
# isn't the plain view (a sign-in or access page) counts as private too.
module Article::GoogleDoc
  DOCUMENT = %r{\Ahttps://docs\.google\.com/document/(?:u/\d+/)?d/([\w-]{25,})}
  EDITOR_MARKER = "kix-appview"
  TEXT_MARKER = "doc-content"
  TITLE_SUFFIX = " - Google Docs"
  PRIVATE = "this Google Doc isn't shared publicly. Share it with anyone who has the link, or save it with the Texthyper browser extension"

  module_function

  def document?(url)
    url.to_s.match?(DOCUMENT)
  end

  def text_url(url)
    "https://docs.google.com/document/d/#{url[DOCUMENT, 1]}/mobilebasic"
  end

  # The editor's page, which a client sends when it saves an open Doc.
  def editor_page?(html)
    html.to_s.include?(EDITOR_MARKER)
  end

  def fetch_page(url)
    page = Article::Fetcher.fetch_page(text_url(url))
    raise Article::Fetcher::Error, PRIVATE unless page.body.include?(TEXT_MARKER)
    page
  rescue Article::Fetcher::Error => error
    raise Article::Fetcher::Error, PRIVATE if error.message.include?("answered 401")
    raise
  end

  def title(title)
    title.to_s.delete_suffix(TITLE_SUFFIX)
  end
end
