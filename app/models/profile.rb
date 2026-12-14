# The owner's curated "sobre você", with the name, role and e-mail (C-10).
class Profile < ApplicationRecord
  validates :name, presence: true
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
end
