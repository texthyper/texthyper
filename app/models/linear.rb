# Linear, where readers' article reports go (Article::Report): an issue in
# the Texthyper team's Triage, labelled Report, per domain, and a comment
# on it for each later report while it is open. Agents' feedback about the
# MCP server (McpFeedback) goes there too, labelled Feedback, an issue
# each. The GraphQL API with a personal API key (LINEAR_API_KEY, from
# 1Password through Kamal); unconfigured, nothing is sent, which
# development and test rely on.
module Linear
  API_URL = "https://api.linear.app/graphql"
  TEXTHYPER_TEAM_ID = "f186b8d8-9d26-4149-a2df-9d2837129e98"
  REPORT_LABEL_ID = "3dc10633-50ae-43cf-8b7b-67b7a2a39270"
  FEEDBACK_LABEL_ID = "b08788c8-dfc4-49e7-b0aa-ff75820b6bba"

  class Error < StandardError; end

  Issue = Data.define(:id, :url)

  class << self
    def configured?
      api_key.present?
    end

    def create_issue(title:, description:, label_id: REPORT_LABEL_ID)
      data = query(<<~GRAPHQL, input: { teamId: TEXTHYPER_TEAM_ID, stateId: triage_state_id, labelIds: [ label_id ], title: title, description: description }.compact)
        mutation($input: IssueCreateInput!) {
          issueCreate(input: $input) { success issue { id url } }
        }
      GRAPHQL
      issue = data.dig("issueCreate", "issue") or raise Error, "issueCreate returned no issue"
      Issue.new(id: issue["id"], url: issue["url"])
    end

    def create_comment(issue_id:, body:)
      query(<<~GRAPHQL, input: { issueId: issue_id, body: body })
        mutation($input: CommentCreateInput!) {
          commentCreate(input: $input) { success }
        }
      GRAPHQL
    end

    # Whether the issue is still being worked on: not done, canceled or
    # marked a duplicate.
    def open_issue?(id)
      data = query(<<~GRAPHQL, id: id)
        query($id: String!) { issue(id: $id) { state { type } } }
      GRAPHQL
      data.dig("issue", "state", "type").in?(%w[ triage backlog unstarted started ])
    end

    private
      def triage_state_id
        query(<<~GRAPHQL, id: TEXTHYPER_TEAM_ID).dig("team", "triageIssueState", "id")
          query($id: String!) { team(id: $id) { triageIssueState { id } } }
        GRAPHQL
      end

      def api_key
        ENV["LINEAR_API_KEY"]
      end

      def query(graphql, variables)
        response = connection.post(API_URL, { query: graphql, variables: variables })
        raise Error, "Linear API responded #{response.status}" unless response.success?

        body = response.body
        raise Error, body["errors"].map { it["message"] }.join("; ") if body["errors"].present?

        body["data"]
      end

      def connection
        Faraday.new do |faraday|
          faraday.request :json
          faraday.response :json
          faraday.headers["Authorization"] = api_key
          faraday.options.timeout = 15
          faraday.options.open_timeout = 5
        end
      end
  end
end
