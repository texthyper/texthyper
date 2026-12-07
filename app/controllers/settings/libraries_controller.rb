# Settings → Library: export the whole library, import from other apps.
class Settings::LibrariesController < ApplicationController
  include SettingsArea

  def show
    @export = current_user.exports.order(created_at: :desc).first
    @imports = current_user.imports.recent.limit(12)
    @busy = @export&.finished? == false || @imports.any? { |import| !import.finished? }
  end
end
