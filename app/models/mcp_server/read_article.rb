class McpServer::ReadArticle < McpServer::Tool
  # About 10,000 tokens: under the tool-result caps clients put on a single
  # answer, with room left in the context for more than one article.
  PART_LENGTH = 40_000

  tool_name "read_article"
  title "Read an article"
  description "The text of one saved article as Markdown, with its metadata and the user's highlights. Long articles come in parts of about #{PART_LENGTH / 1000}k characters: pass next_offset back as offset to read on."
  input_schema(
    properties: {
      id: { type: "integer", description: "The article's id, from list_articles, search or save_article" },
      offset: { type: "integer", minimum: 0, description: "Where in the text to start, from the previous part's next_offset (default 0)" }
    },
    required: [ "id" ],
    additionalProperties: false
  )
  output_schema(
    article_schema(
      text: { type: %w[ string null ], description: "This part of the article as Markdown; null while it is pending or when extraction failed" },
      note: { type: "string", description: "Why there is no text" },
      length: { type: "integer", description: "Characters in the whole text" },
      next_offset: { type: %w[ integer null ], description: "Pass as offset for the next part; null on the last one" },
      highlights: { type: "array", items: HIGHLIGHT_SCHEMA }
    )
  )
  annotations(read_only_hint: true, idempotent_hint: true, destructive_hint: false, open_world_hint: false)

  def perform(id:, offset: 0)
    article = user.articles.with_list_includes.find(id)
    json = article_json(article)
    return json.merge(text: nil, note: "The text is still being extracted. Try again in a few seconds.") if article.pending?
    return json.merge(text: nil, note: "Extraction failed, so there is no text to read.") if article.failed?

    text = article.content_markdown
    finish = part_end(text, offset)
    json[:highlights] = article.highlights.order(:created_at).map { |highlight| highlight_json(highlight) } if offset.zero?
    json.merge(text: text[offset...finish], length: text.length, next_offset: (finish if finish < text.length))
  end

  private
    # Ends a part at a paragraph break when one falls in its second half.
    def part_end(text, offset)
      limit = offset + PART_LENGTH
      return text.length if limit >= text.length
      paragraph = text.rindex("\n\n", limit)
      paragraph && paragraph > offset + PART_LENGTH / 2 ? paragraph + 2 : limit
    end
end
