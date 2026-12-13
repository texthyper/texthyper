import SwiftData
import SwiftUI
import TexthyperKit
import WidgetKit

@main
struct TexthyperWidgets: WidgetBundle {
    var body: some Widget {
        HighlightsWidget()
    }
}

/// One of the reader's own highlights at random, a new one every few hours.
/// Tapping it opens the article at that passage.
struct HighlightsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: HighlightsTimeline.kind, provider: HighlightsTimeline()) { entry in
            HighlightsWidgetView(entry: entry)
        }
        .configurationDisplayName("Highlights")
        .description("A passage you highlighted, a different one every few hours.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

struct HighlightEntry: TimelineEntry {
    let date: Date
    let highlight: ResurfacedHighlight?
}

struct HighlightsTimeline: TimelineProvider {
    static let kind = "com.texthyper.highlights"
    /// Eight a day: a new one every three hours.
    static let interval: TimeInterval = 3 * 60 * 60
    static let entriesPerTimeline = 8

    static let sample = ResurfacedHighlight(
        id: "sample", articleID: "sample",
        quote: "Books are the treasured wealth of the world and the fit inheritance of generations and nations.",
        color: "yellow", articleTitle: "Reading", articleDomain: "standardebooks.org"
    )

    func placeholder(in context: Context) -> HighlightEntry {
        HighlightEntry(date: .now, highlight: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (HighlightEntry) -> Void) {
        let picked = Self.pick(1, for: context.family).first
        let highlight = context.isPreview ? (picked ?? Self.sample) : picked
        completion(HighlightEntry(date: .now, highlight: highlight))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HighlightEntry>) -> Void) {
        let picked = Self.pick(Self.entriesPerTimeline, for: context.family)
        let now = Date.now
        let entries = picked.isEmpty
            ? [HighlightEntry(date: now, highlight: nil)]
            : picked.enumerated().map { index, highlight in
                HighlightEntry(date: now.addingTimeInterval(Double(index) * Self.interval), highlight: highlight)
            }
        // The app reloads the timeline after it syncs, so new highlights show
        // sooner than this.
        let refresh = now.addingTimeInterval(Double(max(entries.count, 1)) * Self.interval)
        completion(Timeline(entries: entries, policy: .after(refresh)))
    }

    /// Highlights short enough to show whole in the widget's size, drawn
    /// from a few times as many at random. When too few are short enough,
    /// the shortest of the rest make up the count.
    private static func pick(_ count: Int, for family: WidgetFamily) -> [ResurfacedHighlight] {
        guard let container = try? Store.sharedContainer(),
              let candidates = try? ModelContext(container).randomHighlights(count: count * 5) else { return [] }
        let limit = fittingLength(family)
        let fitting = candidates.filter { $0.quote.count <= limit }
        let rest = candidates.filter { $0.quote.count > limit }.sorted { $0.quote.count < $1.quote.count }
        return Array((fitting + rest).prefix(count))
    }

    /// About how many characters of quote each size shows whole.
    static func fittingLength(_ family: WidgetFamily) -> Int {
        switch family {
        case .systemSmall: 90
        case .systemLarge: 420
        case .accessoryRectangular: 80
        default: 170
        }
    }
}

struct HighlightsWidgetView: View {
    let entry: HighlightEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let highlight = entry.highlight {
                if family == .accessoryRectangular {
                    lockScreen(highlight)
                } else {
                    homeScreen(highlight)
                }
            } else {
                empty
            }
        }
        .widgetURL(entry.highlight?.link)
        .containerBackground(for: .widget) { Color(.systemBackground) }
    }

    private func homeScreen(_ highlight: ResurfacedHighlight) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Self.unwrapped(highlight.quote))
                .font(.custom("Literata", size: quoteSize, relativeTo: .body))
                .lineHeight(.multiple(factor: 1.3))
                .minimumScaleFactor(0.75)
                .padding(.leading, 10)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(HighlightColor(highlight.color).swatch)
                        .frame(width: 3)
                        .widgetAccentable()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 1) {
                Text(highlight.articleTitle)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                if family != .systemSmall {
                    Text(highlight.articleDomain)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private func lockScreen(_ highlight: ResurfacedHighlight) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Self.unwrapped(highlight.quote))
                .font(.system(size: 14, design: .serif))
                .lineLimit(3)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel("\(highlight.quote), from \(highlight.articleTitle)")
    }

    /// Without quotation marks around the whole passage: the bar already
    /// marks it as a quote, and an opening mark pushed the first line in.
    /// Only when the two are its only marks of that kind, so a passage like
    /// “Yes,” she said, “now.” keeps them.
    static func unwrapped(_ quote: String) -> String {
        let text = quote.trimmingCharacters(in: .whitespacesAndNewlines)
        let pairs: [(Character, Character)] = [("“", "”"), ("\"", "\""), ("«", "»"), ("„", "“")]
        guard text.count > 2,
              let (open, close) = pairs.first(where: { text.first == $0.0 && text.last == $0.1 }) else { return text }
        let inner = text.dropFirst().dropLast()
        guard !inner.contains(open), !inner.contains(close) else { return text }
        return String(inner)
    }

    private var quoteSize: CGFloat {
        switch family {
        case .systemSmall: 14
        case .systemLarge: 19
        default: 16
        }
    }

    @ViewBuilder private var empty: some View {
        if family == .accessoryRectangular {
            Text("Highlight a passage as you read and it comes back here.")
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "highlighter")
                    .font(.title3)
                    .foregroundStyle(HighlightColor("yellow").tint)
                Spacer(minLength: 0)
                Text("No highlights yet")
                    .font(.subheadline.weight(.semibold))
                Text("Highlight a passage as you read and it comes back here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

#Preview(as: .systemMedium) {
    HighlightsWidget()
} timeline: {
    HighlightEntry(date: .now, highlight: HighlightsTimeline.sample)
    HighlightEntry(date: .now, highlight: nil)
}
