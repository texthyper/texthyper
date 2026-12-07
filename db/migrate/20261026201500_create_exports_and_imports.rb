class CreateExportsAndImports < ActiveRecord::Migration[8.1]
  def change
    # A library export: built in a job, the zip attached with Active Storage.
    create_table :exports do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :status, null: false, default: "pending"
      t.string :error_message
      t.integer :articles_count, null: false, default: 0
      t.integer :highlights_count, null: false, default: 0
      t.boolean :with_images, null: false, default: true
      t.timestamps
    end

    # An import from another app's export file, run in a job; the file is
    # attached with Active Storage and deleted once processed.
    create_table :imports do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :source, null: false
      t.string :status, null: false, default: "pending"
      t.string :error_message
      t.string :filename
      t.integer :articles_count, null: false, default: 0
      t.integer :skipped_count, null: false, default: 0
      t.integer :highlights_count, null: false, default: 0
      t.jsonb :report, null: false, default: {}
      t.timestamps
    end
  end
end
