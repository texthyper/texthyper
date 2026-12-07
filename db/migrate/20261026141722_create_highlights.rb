class CreateHighlights < ActiveRecord::Migration[8.1]
  def change
    create_table :highlights do |t|
      t.references :user, null: false, foreign_key: true
      t.references :article, null: false, foreign_key: { on_delete: :cascade }

      # W3C Web Annotation selectors, see reader/README.md.
      t.jsonb :quote, null: false, default: {}
      t.jsonb :position, null: false, default: {}
      t.string :content_version
      t.string :color, null: false, default: "yellow"
      t.text :comment

      t.bigint :revision, null: false

      t.timestamps
    end
    add_index :highlights, [ :user_id, :created_at ]
    add_index :highlights, :revision
  end
end
