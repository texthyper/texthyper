class Folder < ApplicationRecord
  include Revisioned

  belongs_to :user
  has_many :articles, dependent: :nullify

  normalizes :name, with: ->(name) { name.squish }

  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { scope: :user_id }

  before_create { self.position = (user.folders.maximum(:position) || 0) + 1 if position.zero? }

  def as_json(*)
    { id:, name:, position:, article_count: articles.count, revision:, created_at:, updated_at: }
  end
end
