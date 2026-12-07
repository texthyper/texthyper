# Numbers every change from one database sequence so GET /api/v1/sync can
# page through "everything changed since": each save takes the next
# revision, and destroying leaves a Deletion tombstone with one too.
module Revisioned
  extend ActiveSupport::Concern

  included do
    before_save :take_revision
    after_destroy :leave_tombstone

    scope :changed_since, ->(revision) { where("#{table_name}.revision > ?", revision.to_i).order(:revision) }
  end

  class_methods do
    def next_revision
      connection.select_value("SELECT nextval('revisions')").to_i
    end

    def current_revision
      connection.select_value("SELECT last_value FROM revisions").to_i
    end
  end

  def touch_revision
    update_column(:revision, self.class.next_revision)
  end

  private
    def take_revision
      self.revision = self.class.next_revision
    end

    def leave_tombstone
      Deletion.create!(user_id: user_id, record_type: self.class.name, record_id: id, revision: self.class.next_revision)
    end
end
