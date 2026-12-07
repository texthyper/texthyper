class Tag < ApplicationRecord
  include Revisioned

  belongs_to :user
  has_many :taggings, dependent: :destroy
  has_many :articles, through: :taggings

  normalizes :name, with: ->(name) { name.strip.squish.delete_prefix("#") }

  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { scope: :user_id, case_sensitive: false }

  # Finds or creates by name, case-insensitively.
  def self.named(user, name)
    name = name.to_s.strip.squish.delete_prefix("#")
    return nil if name.blank?
    user.tags.where("lower(name) = ?", name.downcase).first || user.tags.create!(name: name)
  end

  def as_json(*)
    { id:, name:, article_count: articles.count, revision:, created_at:, updated_at: }
  end
end
