# Accounts become passwordless: a six-digit code or a link by email
# (LoginCode, User#generate_token_for(:sign_in)). The suppression list keeps
# mail away from addresses SES reported as bounced or complaining.
class PasswordlessAccounts < ActiveRecord::Migration[8.1]
  def change
    create_table :login_codes do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.string :code_digest, null: false
      t.integer :attempts, null: false, default: 0
      t.datetime :expires_at, null: false
      t.timestamps
    end

    create_table :suppressions do |t|
      t.string :email, null: false, index: { unique: true }
      t.string :reason, null: false
      t.datetime :suppressed_at, null: false
      t.timestamps
    end

    # Nothing reads the column any more (has_secure_password is gone in the
    # same deploy), and the app runs a single instance, so the two-step
    # ignored_columns dance strong_migrations asks for buys nothing here.
    safety_assured { remove_column :users, :password_digest, :string }
  end
end
