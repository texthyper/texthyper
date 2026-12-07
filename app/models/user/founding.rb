# The founding tier: the first accounts, up to founding_limit in
# config/texthyper.yml, keep everything that's free today for good. A deleted
# founding account frees its place. The homepage offers it while places are left.
module User::Founding
  extend ActiveSupport::Concern

  included do
    scope :founding, -> { where(founding: true) }

    before_create { self.founding = User.founding.count < User.founding_limit }
  end

  class_methods do
    def founding_limit
      Rails.configuration.texthyper.founding_limit
    end

    def founding_taken
      Rails.cache.fetch("users/founding_taken", expires_in: 1.minute) { founding.count }
    end

    def founding_open?
      founding_taken < founding_limit
    end
  end
end
