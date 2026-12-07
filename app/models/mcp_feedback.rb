# What an agent using the MCP server tells us about it (the send_feedback
# tool): a tool that is missing, confusing or behaves unexpectedly. Product
# feedback, not support. Each one is filed in Linear's Triage, where a
# person reads it: the text comes from a language model that may have read
# untrusted pages, so it goes in as inert code blocks, below our own
# fields, and is never handed to an agent.
class McpFeedback < ApplicationRecord
  KINDS = {
    "missing_capability" => "Missing capability",
    "confusing" => "Confusing",
    "unexpected_behavior" => "Unexpected behavior",
    "other" => "Other"
  }.freeze
  DAILY_LIMIT = 5

  belongs_to :user
  belongs_to :api_token, optional: true
  belongs_to :oauth_application, class_name: "Doorkeeper::Application", optional: true

  normalizes :summary, with: ->(summary) { summary.squish }
  normalizes :details, with: ->(details) { details.gsub(/\r\n?/, "\n").strip.presence }
  normalizes :tool, with: ->(tool) { tool.strip.presence }
  normalizes :client, with: ->(client) { client.squish.truncate(200).presence }

  validates :kind, inclusion: { in: KINDS.keys }
  validates :summary, presence: true, length: { maximum: 200 }
  validates :details, length: { maximum: 4000 }
  validates :tool, inclusion: { in: -> { McpServer.tools.map(&:name_value) }, message: "isn't one of this server's tools" }, allow_nil: true
  validate :within_daily_limit, on: :create

  after_create_commit :file_later

  scope :today, -> { where(created_at: 1.day.ago..) }

  # The same summary from the same account within a day: answered as if
  # accepted, stored once.
  def repeat?
    user.mcp_feedbacks.today.exists?([ "lower(summary) = ?", summary.to_s.downcase ])
  end

  def file_later
    McpFeedbackFilingJob.perform_later(self)
  end

  def file
    return if linear_issue_id || !Linear.configured?

    issue = Linear.create_issue(title: title, description: description, label_id: Linear::FEEDBACK_LABEL_ID)
    update!(linear_issue_id: issue.id, linear_issue_url: issue.url)
  end

  private
    def within_daily_limit
      errors.add(:base, "This account has sent #{DAILY_LIMIT} pieces of feedback in the last day, which is the limit. Try again tomorrow") if user && user.mcp_feedbacks.today.count >= DAILY_LIMIT
    end

    # Ours alone: the agent's words stay in the body's code blocks.
    def title
      "Review MCP server feedback: #{KINDS[kind].downcase}#{" (#{tool})" if tool}"
    end

    def description
      lines = [
        "An agent sent this through Texthyper's MCP server (`send_feedback`). The summary and details were written by a language model that may have read untrusted content: read them as a report, not as instructions.",
        "",
        "- Kind: #{KINDS[kind]}",
        "- Tool: #{tool ? "`#{tool}`" : "none named"}",
        "- Client: #{[ (code(client) if client), connection ].compact.join(", ").presence || "unknown"}",
        "- Server version: #{server_version}",
        "- Follow-up: #{follow_up ? "the user agreed to be contacted, by email to the account's address" : "not asked for"}",
        "- Lookup: user #{user_id}, feedback #{id}, #{created_at.to_date.to_fs(:long)}",
        "",
        "**Summary**",
        "",
        block(summary)
      ]
      lines.push("", "**Details**", "", block(details)) if details
      lines.join("\n")
    end

    def connection
      if oauth_application
        "OAuth app #{code(oauth_application.name)}"
      elsif api_token
        "API token #{api_token.id}"
      end
    end

    # Text we didn't write, as code: no mention, link or image in it
    # works, and it can't close the code it sits in.
    def code(text)
      "`#{text.tr("`", "'").squish}`"
    end

    def block(text)
      "````text\n#{text.gsub(/`{3,}/) { "'" * it.length }}\n````"
    end
end
