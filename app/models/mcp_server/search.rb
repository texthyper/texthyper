class McpServer::Search < McpServer::Tool
  tool_name "search"
  title "Search the library"
  description "Full-text search over everything the user saved, archived articles included: titles, authors and article text, best match first. Each result carries a snippet of the matching text with the hits in **bold**."
  input_schema(
    properties: {
      query: { type: "string", description: %(Words to find. "Quoted phrases" match exactly and -word excludes a word.) },
      limit: { type: "integer", minimum: 1, maximum: 50, description: "Results per page (default 10)" },
      cursor: { type: "string", description: "The next_cursor of the previous page, to fetch the next one" }
    },
    required: [ "query" ],
    additionalProperties: false
  )
  output_schema(
    properties: {
      articles: { type: "array", items: article_schema(snippet: { type: "string", description: "The matching text, hits in **bold**" }) },
      next_cursor: NEXT_CURSOR_SCHEMA
    },
    required: [ "articles" ]
  )
  annotations(read_only_hint: true, idempotent_hint: true, destructive_hint: false, open_world_hint: false)

  def perform(query:, limit: 10, cursor: nil)
    offset = cursor.to_i
    articles = user.articles.search(query).with_search_snippets(query).with_list_includes.offset(offset).limit(limit + 1).to_a
    {
      articles: articles.first(limit).map { |article| article_json(article).merge(snippet: article.search_snippet.to_s.gsub(%r{</?mark>}, "**")) },
      next_cursor: (articles.size > limit ? (offset + limit).to_s : nil)
    }
  end
end
