class AddSettingsToUsers < ActiveRecord::Migration[8.1]
  def change
    # Appearance and reader preferences (theme, font, size, width, ...),
    # see User::Preferences.
    add_column :users, :preferences, :jsonb, null: false, default: {}
  end
end
