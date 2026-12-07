# The first 1,000 accounts keep what's free today when a paid plan arrives
# (User::Founding). Every account that exists now is one of them: the column
# arrives true for those rows, then new rows default to false and the model
# decides at signup.
class AddFoundingToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :founding, :boolean, null: false, default: true
    change_column_default :users, :founding, from: true, to: false
  end
end
