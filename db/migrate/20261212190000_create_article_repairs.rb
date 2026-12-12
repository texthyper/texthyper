# An article caught by the scan after a fix (Article::Repair): extracted
# again, and its owner told once per fix about the ones that came out better.
class CreateArticleRepairs < ActiveRecord::Migration[8.1]
  def change
    create_table :article_repairs do |t|
      t.references :article, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :fix, null: false
      t.string :prior_status, null: false
      t.string :prior_content_digest
      t.datetime :settled_at
      t.boolean :improved, null: false, default: false
      t.datetime :notified_at

      t.timestamps
    end
    add_index :article_repairs, [ :fix, :article_id ], unique: true
    add_index :article_repairs, [ :fix, :user_id ]
  end
end
