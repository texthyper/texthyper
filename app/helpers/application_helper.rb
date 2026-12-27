module ApplicationHelper
  # GA4 (shared/google_analytics) on the marketing and login pages. No id
  # means no gtag.js, as in development and test.
  def google_analytics_id
    Rails.application.credentials.dig(:google_analytics, :measurement_id)
  end

  # The first-party path gtag.js loads from and sends its hits to, on the
  # page's own host: the gateway answers on the apex and the app host alike.
  def google_analytics_base_url
    "https://#{request.host}/metrics"
  end

  # The <html> attributes the themes and list density read (application.css).
  def appearance_attributes
    prefs = current_user&.effective_preferences || User::Preferences::DEFAULTS
    tag.attributes("data-theme": prefs["theme"], "data-auto-dark": prefs["auto_dark"], "data-condensed": prefs["condensed"], "data-thumbnails": prefs["thumbnails"])
  end

  def time_ago(time)
    return "" unless time
    tag.time(time_ago_in_words_short(time), datetime: time.iso8601, title: time.to_fs(:long))
  end

  def time_ago_in_words_short(time)
    seconds = Time.current - time
    case seconds
    when 0...60 then "now"
    when 60...3600 then "#{(seconds / 60).floor}m ago"
    when 3600...86_400 then "#{(seconds / 3600).floor}h ago"
    when 86_400...(30 * 86_400) then "#{(seconds / 86_400).floor}d ago"
    when (30 * 86_400)...(365 * 86_400) then "#{(seconds / (30 * 86_400)).floor}mo ago"
    else "#{(seconds / (365 * 86_400)).floor}y ago"
    end
  end

  def compact_number(number)
    number_to_human(number, format: "%n%u", units: { thousand: "k", million: "m" }, precision: 2, significant: true, strip_insignificant_zeros: true).delete(" ")
  end

  # The bookmarklet opens /save with the page's URL and title; the
  # SavesController does the rest. Kept tiny so it survives bookmark sync.
  def bookmarklet_source
    "javascript:location.href='#{save_url(subdomain: "app")}?url='+encodeURIComponent(location.href)+'&title='+encodeURIComponent(document.title)"
  end

  # The keyboard map, for the ? dialog in the app and the help page.
  def keyboard_shortcuts
    {
      "Global" => [ [ "Command palette: search, save a link, jump anywhere", %w[⌘ K] ], [ "Command palette", %w[/] ], [ "Show keyboard shortcuts", %w[?] ] ],
      "Article list" => [ [ "Previous article", %w[↑] ], [ "Next article", %w[↓] ], [ "Open article", %w[Enter] ], [ "Select all articles", %w[⌘ A] ], [ "Extend selection up", %w[Shift ↑] ], [ "Extend selection down", %w[Shift ↓] ], [ "Archive", %w[a] ], [ "Toggle like", %w[l] ], [ "Move to folder", %w[m] ], [ "Tag", %w[t] ], [ "Edit", %w[e] ], [ "Delete", %w[d] ] ],
      "Reader" => [ [ "Back to the list", %w[Esc] ], [ "Like", %w[l] ], [ "Archive", %w[a] ], [ "Tags", %w[t] ], [ "Move to folder", %w[m] ], [ "Edit article", %w[e] ], [ "Delete", %w[d] ], [ "Notes panel", %w[n] ], [ "Highlight selection", %w[h] ] ]
    }
  end

  # The site's archived icon, or its initial while there is none.
  def favicon_for(article)
    if article.favicon.attached?
      image_tag article.favicon, class: "favicon", alt: "", loading: "lazy"
    else
      tag.span article.domain.to_s.delete_prefix("www.").first, class: "favicon-fallback", aria: { hidden: true }
    end
  end

  def notes_badge(count)
    return if count.zero?
    tag.span(pluralize(count, "note"), class: "inline-block rounded-md bg-note text-note-ink text-[11px] font-medium px-1.5 py-0.5")
  end
end
