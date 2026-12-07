# Preview all emails at http://localhost:3000/rails/mailers/user_mailer
class UserMailerPreview < ActionMailer::Preview
  def login_code
    UserMailer.with(user: User.first).login_code
  end

  def welcome
    UserMailer.with(user: User.first).welcome
  end

  def deletion_code
    UserMailer.with(user: User.first).deletion_code
  end
end
