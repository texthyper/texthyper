# One thing the apps' What's New or review screen did, counted so we can see
# whether asking for reviews after a major update works.
class PromptEvent < ApplicationRecord
  PROMPTS = %w[ whats_new review ].freeze
  NAMES = %w[ shown requested rated feedback ].freeze

  belongs_to :user

  validates :prompt, inclusion: { in: PROMPTS }
  validates :name, inclusion: { in: NAMES }
  validates :platform, inclusion: { in: ApiToken.platforms.keys }
  validates :app_version, length: { maximum: 50 }
end
