# The MCP server at /mcp (docs/mcp.md). Each tool is a thin layer over the
# same models the JSON API uses, answering with compact JSON: results land
# in a language model's context, so images, digests and sync revisions are
# left out.
module McpServer
  VERSION = "1.2.0"
  SUPPORT_EMAIL = "hello@texthyper.com"

  Error = Class.new(StandardError)

  INSTRUCTIONS = <<~TEXT
    Texthyper is the user's read-it-later library: articles they saved from the web, archived
    as clean text, with their highlights and notes. Articles are referred to by numeric id.

    list_articles shows the reading list (unread by default; liked, archived or all, and by
    folder or tag), search finds articles by words in their title, author or text, and
    read_article returns one article's text. list_highlights shows what the user marked, in
    one article or across the library. save_article adds a URL; its text is extracted in the
    background, so read_article answers once status is "ready". create_highlight marks a
    passage, quoted exactly as read_article returned it.

    Every article has an app_url that opens it in Texthyper; link it when you mention one.

    send_feedback tells Texthyper's developers when you can't do something through this
    server, or when a tool's result or behavior surprised you. It is not support: questions
    about the user's account or data go to #{SUPPORT_EMAIL}.
  TEXT

  def self.server(host:, user_agent: nil)
    MCP::Server.new(
      name: "texthyper",
      title: "Texthyper",
      version: VERSION,
      website_url: "https://texthyper.com",
      instructions: INSTRUCTIONS,
      tools: tools,
      server_context: { host: host, user_agent: user_agent }
    )
  end

  def self.tools
    library_tools + [ McpServer::SendFeedback ]
  end

  # The tools that work on the user's library, which send_feedback can be about.
  def self.library_tools
    [
      McpServer::ListArticles, McpServer::Search, McpServer::ReadArticle,
      McpServer::ListHighlights, McpServer::SaveArticle, McpServer::CreateHighlight
    ]
  end
end
