class CreateArticles < ActiveRecord::Migration[8.1]
  def change
    create_table :articles do |t|
      t.references :user, null: false, foreign_key: true
      t.references :folder, foreign_key: { on_delete: :nullify }

      t.string :url, null: false, limit: 2048
      t.string :title, null: false, default: ""
      t.string :author
      t.string :site_name
      t.string :domain
      t.datetime :published_at
      # saved_at is separate from created_at so an import can keep the
      # original save dates.
      t.datetime :saved_at, null: false
      t.text :excerpt
      t.string :lead_image_url, limit: 2048
      t.integer :word_count, null: false, default: 0

      t.string :status, null: false, default: "pending"
      t.string :error_message
      t.boolean :liked, null: false, default: false
      t.datetime :liked_at
      t.boolean :archived, null: false, default: false
      t.datetime :archived_at

      t.float :progress_fraction, null: false, default: 0.0
      t.integer :progress_position, null: false, default: 0
      t.datetime :progress_updated_at

      # The archive: the page as fetched (gzipped), the extracted article and
      # its digest, which highlights are anchored against, plus the plain
      # text for search.
      t.binary :original_html_gz
      t.string :original_source # "fetched" or "client"
      t.text :content_html
      t.string :content_version
      t.text :content_text
      t.virtual :search_vector, type: :tsvector, stored: true,
        as: "setweight(to_tsvector('english', coalesce(title, '')), 'A') || setweight(to_tsvector('english', coalesce(author, '')), 'B') || setweight(to_tsvector('english', coalesce(content_text, '')), 'C')"

      t.bigint :revision, null: false

      t.timestamps
    end
    add_index :articles, [ :user_id, :url ], unique: true
    add_index :articles, [ :user_id, :archived, :saved_at ]
    add_index :articles, [ :user_id, :liked, :saved_at ]
    add_index :articles, :search_vector, using: :gin
    add_index :articles, :revision
  end
end
