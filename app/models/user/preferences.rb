# Appearance and reader settings, kept in users.preferences (jsonb) so they
# follow the account across browsers and into the iOS app.
module User::Preferences
  extend ActiveSupport::Concern

  THEMES = %w[light sepia dark black].freeze
  FONTS = {
    "literata" => "Literata",
    "georgia" => "Georgia",
    "charter" => "Charter",
    "system" => "System sans",
    "helvetica" => "Helvetica",
    "atkinson" => "Atkinson Hyperlegible"
  }.freeze
  DEFAULTS = {
    "theme" => "light",
    "auto_dark" => true,
    "condensed" => false,
    "thumbnails" => false,
    "font" => "literata",
    "font_size" => 3,     # 1..7, see reader.css
    "width" => 2,         # 1..3
    "justify" => false
  }.freeze

  included do
    DEFAULTS.each_key do |key|
      define_method(key) { preferences.fetch(key, DEFAULTS[key]) }
    end
  end

  def update_preferences(changes)
    allowed = changes.to_h.slice(*DEFAULTS.keys)
    allowed["theme"] = DEFAULTS["theme"] unless THEMES.include?(allowed["theme"]) || !allowed.key?("theme")
    allowed["font"] = DEFAULTS["font"] unless FONTS.key?(allowed["font"]) || !allowed.key?("font")
    allowed["font_size"] = allowed["font_size"].to_i.clamp(1, 7) if allowed.key?("font_size")
    allowed["width"] = allowed["width"].to_i.clamp(1, 3) if allowed.key?("width")
    %w[auto_dark condensed thumbnails justify].each do |key|
      allowed[key] = ActiveModel::Type::Boolean.new.cast(allowed[key]) if allowed.key?(key)
    end
    update(preferences: preferences.merge(allowed))
  end

  def effective_preferences
    DEFAULTS.merge(preferences)
  end
end
