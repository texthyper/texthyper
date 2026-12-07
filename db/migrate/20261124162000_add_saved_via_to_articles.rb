# Where an article was saved from (Article::SAVED_VIA) and, over MCP, the
# name of the app that saved it. Blank for articles from before this.
class AddSavedViaToArticles < ActiveRecord::Migration[8.1]
  def change
    add_column :articles, :saved_via, :string
    add_column :articles, :saved_via_app, :string
  end
end
