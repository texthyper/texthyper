class McpServer::ListHighlights < McpServer::Tool
  tool_name "list_highlights"
  title "List highlights"
  description "The passages the user highlighted, with their notes. Give article_id for one article's highlights in reading order; leave it out for the most recent highlights across the whole library."
  input_schema(
    properties: {
      article_id: { type: "integer", description: "Only this article's highlights" },
      limit: { type: "integer", minimum: 1, maximum: 200, description: "Highlights per page (default 50)" },
      cursor: { type: "string", description: "The next_cursor of the previous page, to fetch the next one" }
    },
    required: [],
    additionalProperties: false
  )
  output_schema(
    properties: { highlights: { type: "array", items: HIGHLIGHT_SCHEMA }, next_cursor: NEXT_CURSOR_SCHEMA },
    required: [ "highlights" ]
  )
  annotations(read_only_hint: true, idempotent_hint: true, destructive_hint: false, open_world_hint: false)

  def perform(article_id: nil, limit: 50, cursor: nil)
    scope = article_id ? user.articles.find(article_id).highlights.order(:created_at, :id) : user.highlights.order(created_at: :desc, id: :desc)
    offset = cursor.to_i
    highlights = scope.includes(:article).offset(offset).limit(limit + 1).to_a
    {
      highlights: highlights.first(limit).map { |highlight| highlight_json(highlight).merge(article_title: highlight.article.display_title) },
      next_cursor: (highlights.size > limit ? (offset + limit).to_s : nil)
    }
  end
end
