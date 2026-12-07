class Deletion < ApplicationRecord
  belongs_to :user

  scope :changed_since, ->(revision) { where("revision > ?", revision.to_i).order(:revision) }
end
