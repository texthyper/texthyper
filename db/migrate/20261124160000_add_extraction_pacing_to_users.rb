# When each account's next extraction may start (User::ExtractionPacing).
class AddExtractionPacingToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :save_extractions_paced_until, :datetime
    add_column :users, :bulk_extractions_paced_until, :datetime
  end
end
