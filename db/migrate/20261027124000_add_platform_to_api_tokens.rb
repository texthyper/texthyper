class AddPlatformToApiTokens < ActiveRecord::Migration[8.1]
  def change
    add_column :api_tokens, :platform, :string, null: false, default: "api"
  end
end
