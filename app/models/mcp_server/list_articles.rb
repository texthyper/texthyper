class McpServer::ListArticles < McpServer::Tool
  tool_name "list_articles"
  title "List articles"
  description "List the user's saved articles, newest saved first. Defaults to the unread reading list; filter by state, folder or tag. Returns metadata only; read_article returns an article's text."
  input_schema(
    properties: {
      state: { type: "string", enum: %w[ unread liked archived all ], description: "unread (the reading list, default), liked, archived, or all" },
      folder: { type: "string", description: "Only articles in the folder with this name" },
      tag: { type: "string", description: "Only articles with this tag" },
      limit: { type: "integer", minimum: 1, maximum: 100, description: "Articles per page (default 20)" },
      cursor: { type: "string", description: "The next_cursor of the previous page, to fetch the next one" }
    },
    required: [],
    additionalProperties: false
  )
  output_schema(
    properties: { articles: { type: "array", items: ARTICLE_SCHEMA }, next_cursor: NEXT_CURSOR_SCHEMA },
    required: [ "articles" ]
  )
  annotations(read_only_hint: true, idempotent_hint: true, destructive_hint: false, open_world_hint: false)

  def perform(state: "unread", folder: nil, tag: nil, limit: 20, cursor: nil)
    scope = user.articles.with_list_includes.in_state(state)
    scope = scope.in_folder(find_folder(folder)) if folder.present?
    scope = scope.tagged(tag.strip.delete_prefix("#")) if tag.present?
    articles = Cursor.page(scope.order(saved_at: :desc, id: :desc), cursor, limit: limit)
    { articles: articles.map { |article| article_json(article) }, next_cursor: Cursor.next(articles, limit: limit) }
  end
end
