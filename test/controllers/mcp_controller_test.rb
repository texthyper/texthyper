require "test_helper"

class McpControllerTest < ActionDispatch::IntegrationTest
  def rpc(method, params = nil, token: "marc-iphone-token")
    body = { jsonrpc: "2.0", id: 1, method: method, params: params }.compact
    headers = { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream", "MCP-Protocol-Version" => "2025-06-18" }
    headers["Authorization"] = "Bearer #{token}" if token
    post mcp_path, params: body.to_json, headers: headers
    JSON.parse(response.body) if response.body.present?
  end

  def call_tool(name, **arguments)
    result = rpc("tools/call", { name: name, arguments: arguments })["result"]
    flunk("#{name} failed: #{result.dig("content", 0, "text")}") if result["isError"]
    McpServer.tools.find { |tool| tool.name_value == name }.output_schema.validate_result(result["structuredContent"])
    result["structuredContent"]
  end

  def tool_error(name, **arguments)
    result = rpc("tools/call", { name: name, arguments: arguments })["result"]
    assert result["isError"], "expected #{name} to fail"
    result.dig("content", 0, "text")
  end

  test "initialize describes the server" do
    body = rpc("initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "test", version: "1" } })
    assert_response :success
    assert_equal "texthyper", body.dig("result", "serverInfo", "name")
    assert_match "read-it-later", body.dig("result", "instructions")
    assert_match "send_feedback", body.dig("result", "instructions")
    assert_match "not support", body.dig("result", "instructions")
  end

  test "lists the tools" do
    names = rpc("tools/list").dig("result", "tools").map { |tool| tool["name"] }
    assert_equal %w[ list_articles search read_article list_highlights save_article create_highlight send_feedback ], names
  end

  test "every tool says how it is signed in to, what it returns and what it changes" do
    rpc("tools/list").dig("result", "tools").each do |tool|
      assert_equal [ { "type" => "oauth2", "scopes" => [ "mcp" ] } ], tool.dig("_meta", "securitySchemes"), tool["name"]
      assert tool["title"].present?, tool["name"]
      assert_equal tool["title"], tool.dig("annotations", "title"), tool["name"]
      assert_equal "object", tool.dig("outputSchema", "type"), tool["name"]
      assert_equal %w[ destructiveHint idempotentHint openWorldHint readOnlyHint title ], tool["annotations"].keys.sort, tool["name"]
    end
  end

  test "requires a token" do
    rpc("tools/list", token: nil)
    assert_response :unauthorized
    assert_match %r{\ABearer realm="Texthyper", resource_metadata="http://app.localhost/.well-known/oauth-protected-resource/mcp"\z}, response.headers["WWW-Authenticate"]

    rpc("tools/list", token: "nope")
    assert_response :unauthorized
  end

  test "marks the token as used" do
    api_tokens(:marc_iphone).update_column(:last_used_at, nil)
    rpc("tools/list")
    assert_not_nil api_tokens(:marc_iphone).reload.last_used_at
  end

  test "sends browsers to the setup page on the apex" do
    get mcp_path, headers: { "Accept" => "text/html" }
    assert_redirected_to "http://localhost/mcp"
  end

  test "list_articles shows the unread list by default and filters" do
    result = call_tool("list_articles")
    ids = result["articles"].map { |article| article["id"] }
    assert_includes ids, articles(:emerson).id
    assert_not_includes ids, articles(:archived).id
    assert_not_includes ids, articles(:others_article).id

    emerson = result["articles"].find { |article| article["id"] == articles(:emerson).id }
    assert_equal "http://app.localhost/articles/#{articles(:emerson).id}", emerson["app_url"]
    assert_equal %w[ longreads management ], emerson["tags"].sort
    assert_equal 44, emerson["reading_time_minutes"]
    assert_nil emerson["content_html"]

    assert_equal [ articles(:archived).id ], call_tool("list_articles", state: "archived")["articles"].map { |article| article["id"] }
    assert_equal [ articles(:stevenson).id ], call_tool("list_articles", folder: "startups")["articles"].map { |article| article["id"] }
    assert_equal [ articles(:emerson).id ], call_tool("list_articles", tag: "#Management")["articles"].map { |article| article["id"] }
  end

  test "list_articles pages with next_cursor" do
    first = call_tool("list_articles", state: "all", limit: 2)
    second = call_tool("list_articles", state: "all", limit: 2, cursor: first["next_cursor"])
    assert_equal users(:marc).articles.order(saved_at: :desc).limit(4).ids, (first["articles"] + second["articles"]).map { |article| article["id"] }
  end

  test "list_articles names the folders when one doesn't exist" do
    assert_equal "No folder named \"Essays\". Folders: Startups, Video.", tool_error("list_articles", folder: "Essays")
  end

  test "search finds articles with a snippet" do
    result = call_tool("search", query: "sentiment")
    assert_equal [ articles(:emerson).id ], result["articles"].map { |article| article["id"] }
    assert_match(/\*\*sentiment\*\*/i, result["articles"].first["snippet"])
  end

  test "read_article returns the text and highlights" do
    result = call_tool("read_article", id: articles(:emerson).id)
    assert result["text"].start_with?("I read the other day some verses")
    assert_includes result["text"], "it may.\n\nThe sentiment"
    assert_nil result["next_offset"]
    assert_equal [ "original and not conventional", "The sentiment they instil is of more value than any thought they may contain." ], result["highlights"].map { |highlight| highlight["text"] }
  end

  test "read_article reads a long article in parts" do
    paragraph = ([ "word" ] * 6_000).join(" ")
    article = users(:marc).articles.new(url: "https://example.com/long", status: "ready")
    article.set_content("<p>#{paragraph}</p>" * 3)
    article.save!

    parts = [ call_tool("read_article", id: article.id) ]
    assert_equal paragraph.length + 2, parts.first["next_offset"]
    parts << call_tool("read_article", id: article.id, offset: parts.last["next_offset"]) while parts.last["next_offset"]
    assert_equal 3, parts.size
    assert_nil parts.last["highlights"]
    assert_equal article.content_markdown, parts.sum("") { |part| part["text"] }
  end

  test "read_article explains a pending article" do
    result = call_tool("read_article", id: articles(:pending).id)
    assert_nil result["text"]
    assert_match "still being extracted", result["note"]
  end

  test "tools only see the token owner's library" do
    assert_equal "No article with id #{articles(:others_article).id} in this library.", tool_error("read_article", id: articles(:others_article).id)
    assert_equal "No article with id #{articles(:others_article).id} in this library.", tool_error("create_highlight", article_id: articles(:others_article).id, quote: "Secret content")
    assert_not_includes call_tool("list_highlights")["highlights"].map { |highlight| highlight["id"] }, highlights(:others_highlight).id
  end

  test "list_highlights for one article or the whole library" do
    in_order = call_tool("list_highlights", article_id: articles(:emerson).id)["highlights"]
    assert_equal [ highlights(:original).id, highlights(:sentiment).id ], in_order.map { |highlight| highlight["id"] }

    recent = call_tool("list_highlights", limit: 1)
    assert_equal [ highlights(:sentiment).id ], recent["highlights"].map { |highlight| highlight["id"] }
    assert_equal "The whole chapter in one line.", recent["highlights"].first["comment"]
    assert_equal articles(:emerson).title, recent["highlights"].first["article_title"]
    assert_equal "1", recent["next_cursor"]
  end

  test "save_article saves a URL for extraction and adds tags" do
    result = nil
    assert_enqueued_with(job: ArticleExtractionJob) do
      result = call_tool("save_article", url: "https://example.com/essay?utm_source=x", tags: [ "essays" ])
    end
    article = users(:marc).articles.find(result["id"])
    assert_equal "https://example.com/essay", article.url
    assert_equal "mcp", article.saved_via
    assert_nil article.saved_via_app
    assert_equal "pending", result["status"]
    assert_equal [ "essays" ], result["tags"]
    assert_equal false, result["already_saved"]
  end

  test "save_article returns an article already saved and keeps its tags" do
    result = call_tool("save_article", url: articles(:emerson).url, tags: [ "favorites" ])
    assert_equal articles(:emerson).id, result["id"]
    assert_equal true, result["already_saved"]
    assert_equal %w[ favorites longreads management ], result["tags"].sort
  end

  test "save_article rejects what isn't a web address" do
    assert_equal "Url must be a web address", tool_error("save_article", url: "ftp://example.com/file")
  end

  test "create_highlight anchors a quoted passage" do
    result = call_tool("create_highlight", article_id: articles(:emerson).id, quote: "hears an admonition  in such lines", comment: "Range", color: "blue")
    highlight = Highlight.find(result["id"])
    assert_equal "hears an admonition in such lines", highlight.text
    assert_equal articles(:emerson).normalized_text.index("hears an admonition"), highlight.position["start"]
    assert_equal articles(:emerson).content_version, highlight.content_version
    assert_equal [ "Range", "blue" ], [ highlight.comment, highlight.color ]
  end

  test "create_highlight refuses a passage that isn't in the text" do
    assert_no_difference "Highlight.count" do
      assert_match "isn't in the article's text", tool_error("create_highlight", article_id: articles(:emerson).id, quote: "Not in there")
    end
  end

  test "send_feedback stores what the agent reports, with where it came from" do
    result = nil
    assert_enqueued_with(job: McpFeedbackFilingJob) do
      result = call_tool("send_feedback", kind: "confusing", summary: "  read_article doesn't say   how long an article is ", details: "I wanted to know before reading it in parts.", tool: "read_article", follow_up: true)
    end
    assert_equal true, result["received"]
    assert_match "isn't support", result["message"]
    assert_match "hello@texthyper.com", result["message"]
    assert_match "may reply by email", result["message"]

    feedback = users(:marc).mcp_feedbacks.sole
    assert_equal [ "confusing", "read_article doesn't say how long an article is", "read_article", true ], [ feedback.kind, feedback.summary, feedback.tool, feedback.follow_up ]
    assert_equal "I wanted to know before reading it in parts.", feedback.details
    assert_equal api_tokens(:marc_iphone), feedback.api_token
    assert_equal McpServer::VERSION, feedback.server_version
    assert_nil feedback.client
  end

  test "send_feedback takes null for what is optional" do
    call_tool("send_feedback", kind: "other", summary: "Hello", details: nil, tool: nil, follow_up: nil)
    assert_equal [ nil, nil, false ], users(:marc).mcp_feedbacks.sole.then { [ it.details, it.tool, it.follow_up ] }
  end

  test "send_feedback records the client by its User-Agent" do
    post mcp_path, params: { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: "send_feedback", arguments: { kind: "other", summary: "Hello" } } }.to_json,
      headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream", "MCP-Protocol-Version" => "2025-06-18", "Authorization" => "Bearer marc-iphone-token", "User-Agent" => "claude-code/2.1.0" }
    assert_equal "claude-code/2.1.0", users(:marc).mcp_feedbacks.sole.client
  end

  test "send_feedback checks kind, tool and lengths" do
    assert_no_difference "McpFeedback.count" do
      assert_match(/kind/i, tool_error("send_feedback", kind: "praise", summary: "Nice"))
      assert_match(/tool/i, tool_error("send_feedback", kind: "other", summary: "Nice", tool: "delete_article"))
      assert_match(/summary/i, tool_error("send_feedback", kind: "other", summary: "a" * 201))
      assert_match(/details/i, tool_error("send_feedback", kind: "other", summary: "Nice", details: "a" * 4001))
    end
  end

  test "send_feedback keeps one of a repeated summary and answers as if accepted" do
    call_tool("send_feedback", kind: "other", summary: "Search misses tags")
    assert_no_difference "McpFeedback.count" do
      assert_equal true, call_tool("send_feedback", kind: "confusing", summary: "search misses  tags")["received"]
    end

    travel 25.hours
    assert_difference "McpFeedback.count" do
      call_tool("send_feedback", kind: "other", summary: "Search misses tags")
    end
  end

  test "send_feedback stops at the daily limit" do
    McpFeedback::DAILY_LIMIT.times { |n| call_tool("send_feedback", kind: "other", summary: "Thing #{n}") }
    assert_no_difference "McpFeedback.count" do
      assert_match "Try again tomorrow", tool_error("send_feedback", kind: "other", summary: "One more")
    end

    travel 25.hours
    call_tool("send_feedback", kind: "other", summary: "One more")
  end

  test "send_feedback takes nothing from a blocked account" do
    users(:marc).update!(mcp_feedback_blocked: true)
    assert_no_difference "McpFeedback.count" do
      assert_match "isn't accepted", tool_error("send_feedback", kind: "other", summary: "Again")
    end
  end
end
