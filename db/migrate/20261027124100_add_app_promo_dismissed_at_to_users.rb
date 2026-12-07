class AddAppPromoDismissedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :app_promo_dismissed_at, :datetime
  end
end
