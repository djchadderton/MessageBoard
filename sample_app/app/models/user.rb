class User < ApplicationRecord
  has_secure_password

  before_validation :normalize_username

  validates :username, presence: true, uniqueness: true,
                       format: { with: /\A[a-z0-9_.-]+\z/, message: "can use lowercase letters, numbers, dots, dashes, and underscores" }
  validates :name, presence: true

  private

  def normalize_username
    self.username = username.to_s.strip.downcase
  end
end
