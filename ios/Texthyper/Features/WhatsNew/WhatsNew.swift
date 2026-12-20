import Foundation

/// The What's New screen for a major update, followed by a page asking for a
/// review. "Major" is chosen by hand a few times a year: point `release` at
/// the new version and describe it. Every other version leaves it alone.
enum WhatsNew {
    static let release = Release(
        version: "1.3.2",
        title: "Highlighting, made easier",
        items: [
            Item(
                video: "whatsnew-select",
                title: "Select first, then highlight",
                text: "No more highlights by accident. Select the text, then pick Highlight or Note from the menu. Prefer the old way? It's in Settings, under Reading."
            ),
            Item(
                video: "whatsnew-double-tap",
                title: "Double-tap a paragraph",
                text: "Highlights the whole paragraph or list item at once."
            ),
        ]
    )

    /// What readers have told us, shown on the review page. Only real
    /// quotes from App Store reviews or emails, with the reader's name as
    /// they gave it.
    static let quotes: [Quote] = [
        Quote(text: "I really love this app! It's thoughtfully designed, easy to use, and genuinely useful.", name: "App Store review"),
    ]

    static let appStoreReviewURL = URL(string: "https://apps.apple.com/app/id6827296855?action=write-review")!

    /// After someone taps Rate, the review page stays away this long.
    /// What's New still shows.
    static let reviewCooldown: TimeInterval = 180 * 24 * 60 * 60

    /// Apple shows its rating card at most three times a year and doesn't say
    /// when it didn't. Past that, Rate opens the App Store's review page instead.
    static let systemReviewsPerYear = 3

    struct Release {
        let version: String
        let title: String
        let items: [Item]
    }

    struct Item: Identifiable {
        /// A short muted clip of the feature, `<name>.mp4` in the app bundle.
        let video: String
        let title: String
        let text: String
        var id: String {
            title
        }
    }

    struct Quote: Identifiable {
        let text: String
        let name: String
        var id: String {
            text
        }
    }

    /// Whether this launch shows What's New: the app is at or past the
    /// release, and this device hasn't shown it yet.
    static func isDue(release: String, appVersion: String, seenVersion: String?) -> Bool {
        guard appVersion.compare(release, options: .numeric) != .orderedAscending else { return false }
        guard let seenVersion else { return true }
        return seenVersion.compare(release, options: .numeric) == .orderedAscending
    }

    /// Whether the review page follows What's New.
    static func asksForReview(lastRatedAt: Date?, now: Date = .now) -> Bool {
        guard let lastRatedAt else { return true }
        return now.timeIntervalSince(lastRatedAt) >= reviewCooldown
    }

    /// Whether Rate asks for Apple's rating card, or goes straight to the App
    /// Store, given when it last asked.
    static func usesSystemReview(requestedAt: [Date], now: Date = .now) -> Bool {
        requestedAt.filter { now.timeIntervalSince($0) < 365 * 24 * 60 * 60 }.count < systemReviewsPerYear
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}
