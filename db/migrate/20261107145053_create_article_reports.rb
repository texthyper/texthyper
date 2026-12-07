# A reader's report that an article came out wrong (Article::Report),
# filed in Linear grouped by the article's domain.
class CreateArticleReports < ActiveRecord::Migration[8.1]
  def change
    create_table :article_reports do |t|
      t.references :article, null: false, foreign_key: { on_delete: :cascade }
      t.string :problem, null: false
      t.text :comment
      t.string :domain
      t.string :platform, null: false
      t.string :app_version
      t.string :content_version
      t.string :linear_issue_id
      t.string :linear_issue_url

      t.timestamps
    end
    add_index :article_reports, :domain
  end
end
