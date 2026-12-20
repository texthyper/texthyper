# What the apps' What's New and review screens did (shown, Rate tapped,
# Send feedback tapped), so we can see whether asking for reviews works.
class CreatePromptEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :prompt_events do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :prompt, null: false
      t.string :name, null: false
      t.string :platform, null: false
      t.string :app_version
      t.datetime :created_at, null: false
    end
    add_index :prompt_events, [ :prompt, :name, :created_at ]
  end
end
