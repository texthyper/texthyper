class McpServer::CreateHighlight < McpServer::Tool
  tool_name "create_highlight"
  title "Highlight a passage"
  description "Highlight a passage in a saved article, optionally with a note, as if the user had selected it in the reader. Quote the passage exactly as read_article returned it, within one paragraph and without Markdown markers."
  input_schema(
    properties: {
      article_id: { type: "integer", description: "The article's id" },
      quote: { type: "string", maxLength: Article::Archive::MAX_PASSAGE_LENGTH, description: "The exact passage to highlight, a sentence or a few" },
      comment: { type: "string", description: "A note to attach to the highlight" },
      color: { type: "string", enum: Highlight::COLORS, description: "Highlight color (default yellow)" }
    },
    required: [ "article_id", "quote" ],
    additionalProperties: false
  )
  output_schema(HIGHLIGHT_SCHEMA)
  annotations(read_only_hint: false, idempotent_hint: false, destructive_hint: false, open_world_hint: false)

  def perform(article_id:, quote:, comment: nil, color: "yellow")
    article = user.articles.find(article_id)
    raise McpServer::Error, "The article's text isn't extracted yet, so there is nothing to highlight." unless article.ready?
    selectors = article.locate(quote) || raise(McpServer::Error, "That passage isn't in the article's text. Quote it exactly as read_article returned it, within one paragraph.")
    highlight = article.highlights.create!(**selectors, content_version: article.content_version, comment: comment, color: color)
    highlight_json(highlight).merge(article_title: article.display_title)
  end
end
