# Reading progress: a fraction of the article scrolled, and the normalized
# text offset of the first visible character (reader/reader.js
# visiblePosition), which is the same on every device.
module Article::Progress
  extend ActiveSupport::Concern

  def update_progress(fraction: nil, position: nil, at: Time.current)
    changes = {}
    changes[:progress_fraction] = fraction.to_f.clamp(0.0, 1.0) unless fraction.nil?
    changes[:progress_position] = [ position.to_i, 0 ].max unless position.nil?
    return if changes.empty?
    # A stale update from a device that synced later must not rewind.
    return if progress_updated_at && at < progress_updated_at
    update!(changes.merge(progress_updated_at: at))
  end

  def progress
    { fraction: progress_fraction, position: progress_position, updated_at: progress_updated_at }
  end

  def started?
    progress_fraction > 0.02
  end

  def finished?
    progress_fraction >= 0.98
  end
end
