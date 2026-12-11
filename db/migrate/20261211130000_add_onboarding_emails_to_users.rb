class AddOnboardingEmailsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :onboarding_note_sent_at, :datetime
    add_column :users, :onboarding_nudge_sent_at, :datetime
    add_column :users, :onboarding_unsubscribed_at, :datetime
  end
end
