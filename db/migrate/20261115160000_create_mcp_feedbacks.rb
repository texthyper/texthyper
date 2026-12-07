# What an agent tells us about the MCP server through send_feedback
# (McpFeedback), and the switch that stops taking it from one account.
class CreateMcpFeedbacks < ActiveRecord::Migration[8.1]
  def change
    create_table :mcp_feedbacks do |t|
      t.references :user, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :api_token, foreign_key: { on_delete: :nullify }
      t.references :oauth_application, foreign_key: { on_delete: :nullify }
      t.string :kind, null: false
      t.string :summary, null: false
      t.text :details
      t.string :tool
      t.boolean :follow_up, null: false, default: false
      t.string :client
      t.string :server_version, null: false
      t.string :linear_issue_id
      t.string :linear_issue_url

      t.timestamps
    end
    add_index :mcp_feedbacks, [ :user_id, :created_at ]

    add_column :users, :mcp_feedback_blocked, :boolean, null: false, default: false
  end
end
