# The first-run cards on Home (User::Setup) a user closed before doing them.
class AddDismissedSetupStepsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :dismissed_setup_steps, :string, array: true, default: [], null: false
  end
end
