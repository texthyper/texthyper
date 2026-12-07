class CreateDeletions < ActiveRecord::Migration[8.1]
  def change
    # Tombstones for GET /api/v1/sync: what was deleted, and at which revision.
    create_table :deletions do |t|
      t.references :user, null: false, foreign_key: true
      t.string :record_type, null: false
      t.bigint :record_id, null: false
      t.bigint :revision, null: false

      t.datetime :created_at, null: false
    end
    add_index :deletions, [ :user_id, :revision ]
  end
end
