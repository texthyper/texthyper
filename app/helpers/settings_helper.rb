# The settings area, as in ChatGPT: its own sidebar listing the pages
# (settings/_nav), and a search that finds a page by what's on it, not only
# its name (searching "token" finds API tokens on the Account page,
# "pocket" the import on the Library page). Each page lists those findable
# things as entries; the search sends you to the page, scrolled to the
# entry's anchor. The index is kept here by hand; a test
# (Settings::SidebarTest) fails if an anchor goes missing from its page.
module SettingsHelper
  SettingsPage = Struct.new(:label, :icon, :path, :entries, keyword_init: true) do
    def active?(request)
      request.path == path
    end
  end

  SettingsEntry = Struct.new(:label, :path, keyword_init: true)

  def settings_pages
    @settings_pages ||= [
      SettingsPage.new(label: "Account", icon: "user", path: settings_account_path, entries: settings_entries(settings_account_path,
        "account" => [ "Email address" ],
        "appearance" => [ "Theme", "Auto dark mode", "Condensed list", "Thumbnails" ],
        "api_tokens" => [ "API tokens" ],
        "bookmarklet" => [ "Bookmarklet", "Browser extension" ],
        "delete_account" => [ "Delete account" ])),
      SettingsPage.new(label: "Library", icon: "inbox", path: settings_library_path, entries: settings_entries(settings_library_path,
        "import" => [ "Import" ] + Import::SOURCES.values.map { |label| label.split(" (").first },
        "export" => [ "Export" ]))
    ]
  end

  # What the search looks through, as [entry, page] pairs: every page, then
  # everything on them.
  def settings_search_index
    settings_pages.flat_map do |page|
      [ SettingsEntry.new(label: page.label, path: page.path) ].product([ page ]) + page.entries.product([ page ])
    end
  end

  private
    def settings_entries(path, anchors)
      anchors.flat_map do |anchor, labels|
        labels.map { |label| SettingsEntry.new(label: label, path: "#{path}##{anchor}") }
      end
    end
end
