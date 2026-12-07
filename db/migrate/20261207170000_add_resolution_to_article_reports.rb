# When the fix for a report was deployed and its article re-extracted
# (Article::Report.resolve), the article's content digest just before, and
# when the reader was told.
class AddResolutionToArticleReports < ActiveRecord::Migration[8.1]
  def change
    add_column :article_reports, :resolved_at, :datetime
    add_column :article_reports, :resolved_content_digest, :string
    add_column :article_reports, :thanked_at, :datetime
  end
end
