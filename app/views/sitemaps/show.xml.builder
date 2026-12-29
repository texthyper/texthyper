xml.instruct!
xml.urlset xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9" do
  [ landing_url, help_url, mcp_docs_url, api_docs_url, alternatives_url, *@alternatives.map { |alternative| alternative_url(alternative) }, *@shelves.map { |shelf| shelf_url(shelf.username, shelf) }, privacy_url, terms_url ].each do |url|
    xml.url { xml.loc url }
  end
end
