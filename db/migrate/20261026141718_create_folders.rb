class CreateFolders < ActiveRecord::Migration[8.1]
  def change
    # One sequence numbers every change to a syncable record (articles,
    # folders, tags, highlights, deletions); GET /api/v1/sync pages by it.
    reversible do |direction|
      direction.up { safety_assured { execute "CREATE SEQUENCE revisions" } }
      direction.down { safety_assured { execute "DROP SEQUENCE revisions" } }
    end

    create_table :folders do |t|
      t.references :user, null: false, foreign_key: true
      t.string :name, null: false
      t.integer :position, null: false, default: 0
      t.bigint :revision, null: false

      t.timestamps
    end
    add_index :folders, [ :user_id, :name ], unique: true
    add_index :folders, :revision
  end
end
