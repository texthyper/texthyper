class McpServer::SendFeedback < McpServer::Tool
  tool_name "send_feedback"
  title "Send feedback about this server"
  description "Tell Texthyper's developers about this MCP server: something you couldn't do through it, or a tool whose result or behavior surprised you. It is not support, and nobody answers here: for questions about the user's account or data, they can email #{McpServer::SUPPORT_EMAIL}. Leave out the user's personal data and what their articles say, beyond what explains the problem."
  input_schema(
    properties: {
      kind: { type: "string", enum: McpFeedback::KINDS.keys, description: "missing_capability: you couldn't do something here. confusing: a tool, its description or its result was unclear. unexpected_behavior: a tool did something other than it says." },
      summary: { type: "string", maxLength: 200, description: "The problem in one sentence" },
      details: { type: [ "string", "null" ], maxLength: 4000, description: "What you tried, what happened and what you expected" },
      tool: { type: [ "string", "null" ], enum: McpServer.library_tools.map(&:name_value) + [ "send_feedback", nil ], description: "The tool it is about, if any" },
      follow_up: { type: [ "boolean", "null" ], description: "True only when the user agreed to be contacted about this, by email to their Texthyper address (default false)" }
    },
    required: [ "kind", "summary" ],
    additionalProperties: false
  )
  output_schema(
    properties: { received: { type: "boolean" }, message: { type: "string" } },
    required: %w[ received message ]
  )
  annotations(read_only_hint: false, idempotent_hint: false, destructive_hint: false, open_world_hint: false)

  def perform(kind:, summary:, details: nil, tool: nil, follow_up: false)
    raise McpServer::Error, "Feedback from this account isn't accepted. For help, email #{McpServer::SUPPORT_EMAIL}." if user.mcp_feedback_blocked?

    feedback = user.mcp_feedbacks.new(
      kind: kind, summary: summary, details: details, tool: tool, follow_up: follow_up || false,
      api_token: Current.api_token, oauth_application: Current.oauth_application,
      client: client, server_version: McpServer::VERSION
    )
    raise ActiveRecord::RecordInvalid, feedback unless feedback.valid?(:fields)
    feedback.save! unless feedback.repeat?

    {
      received: true,
      message: "Thanks, this reached Texthyper's developers. #{follow_up ? "They may reply by email to the account's address." : "Nobody replies to it."} It isn't support: for questions about the account or its data, the user can email #{McpServer::SUPPORT_EMAIL}."
    }
  end

  private
    # Who is calling: the client's name and version when the request
    # carries them, otherwise its User-Agent (a stateless server doesn't
    # remember what initialize said).
    def client
      info = @server_context.client_info
      info ? info.values_at(:name, :version).compact.join(" ") : @server_context[:user_agent]
    end
end
