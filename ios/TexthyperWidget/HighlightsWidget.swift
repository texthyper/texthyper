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
        let picked = Self.pick(1, for: context).first
        let highlight = context.isPreview ? (picked ?? Self.sample) : picked
        completion(HighlightEntry(date: .now, highlight: highlight))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HighlightEntry>) -> Void) {
        let picked = Self.pick(Self.entriesPerTimeline, for: context)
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

    /// Highlights that show whole in this widget, drawn from a few times as
    /// many at random. When too few do, the shortest of the rest make up the
    /// count.
    private static func pick(_ count: Int, for context: Context) -> [ResurfacedHighlight] {
        guard let container = try? Store.sharedContainer(),
              let candidates = try? ModelContext(container).randomHighlights(count: count * 5) else { return [] }
        let fitting = fitting(candidates, family: context.family, size: context.displaySize)
        let rest = candidates.filter { !fitting.contains($0) }.sorted { $0.quote.count < $1.quote.count }
        return Array((fitting + rest).prefix(count))
    }

    /// The highlights whose passage shows whole. On the home screen each one
    /// is laid out at the widget's size to see; the lock screen's three lines
    /// hold about 80 characters.
    private static func fitting(
        _ highlights: [ResurfacedHighlight], family: WidgetFamily, size: CGSize
    ) -> [ResurfacedHighlight] {
        guard family != .accessoryRectangular else { return highlights.filter { $0.quote.count <= 80 } }
        // WidgetKit doesn't say which thread it asks on, and views are laid
        // out on the main one.
        let measure: @MainActor () -> [ResurfacedHighlight] = {
            highlights.filter { HighlightCard(highlight: $0, family: family).fits(in: size) }
        }
        return Thread.isMainThread
            ? MainActor.assumeIsolated(measure)
            : DispatchQueue.main.sync { MainActor.assumeIsolated(measure) }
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
                    HighlightCard(highlight: highlight, family: family)
                }
            } else {
                empty
            }
        }
        .widgetURL(entry.highlight?.link)
        .containerBackground(for: .widget) { Color(.systemBackground) }
    }

    private func lockScreen(_ highlight: ResurfacedHighlight) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(HighlightCard.unwrapped(highlight.quote))
                .font(.system(size: 14, design: .serif))
                .lineLimit(3)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel("\(highlight.quote), from \(highlight.articleTitle)")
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

/// A passage with its source under it, as the home screen sizes show it.
struct HighlightCard: View {
    let highlight: ResurfacedHighlight
    let family: WidgetFamily

    var body: some View {
        VStack(alignment: .leading, spacing: Self.spacing) {
            fittedQuote
                .padding(.leading, Self.barInset)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(HighlightColor(highlight.color).swatch)
                        .frame(width: 3)
                        .widgetAccentable()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            source
        }
    }

    /// Whether the whole passage shows in a widget of this size, at the
    /// smallest size if it has to. The timeline asks before it picks a
    /// highlight, so this lays out the same views the widget draws.
    @MainActor func fits(in size: CGSize) -> Bool {
        let smallest = VStack(alignment: .leading, spacing: Self.spacing) {
            quote(Self.scales.last ?? 1).padding(.leading, Self.barInset)
            source
        }
        let width = size.width - 2 * Self.margin
        let needed = UIHostingController(rootView: smallest)
            .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        return needed.height <= size.height - 2 * Self.margin
    }

    /// The passage at the largest size that shows all of it. In a widget
    /// (iOS 27.2) `lineHeight` switches off `minimumScaleFactor` and the
    /// ellipsis: the lines that don't fit are dropped without a trace. So
    /// the sizes are tried here, and a passage too long for the smallest is
    /// set without `lineHeight`, which brings the ellipsis back.
    private var fittedQuote: some View {
        ViewThatFits(in: .vertical) {
            ForEach(Self.scales, id: \.self) { quote($0) }
            Text(text)
                .font(font(Self.scales.last ?? 1).leading(.tight))
        }
    }

    private func quote(_ scale: CGFloat) -> some View {
        Text(text)
            .font(font(scale))
            .lineHeight(.multiple(factor: 1.3))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var source: some View {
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

    private var text: String {
        Self.unwrapped(highlight.quote)
    }

    private func font(_ scale: CGFloat) -> Font {
        .custom("Literata", size: size * scale, relativeTo: .body)
    }

    private var size: CGFloat {
        switch family {
        case .systemSmall: 14
        case .systemLarge: 19
        default: 16
        }
    }

    private static let scales: [CGFloat] = [1, 0.9, 0.8, 0.75]
    private static let spacing: CGFloat = 6
    private static let barInset: CGFloat = 10
    /// The margins the system puts around a home screen widget's content:
    /// 17⅓ points on the iPhone Duo. The timeline isn't told the real ones,
    /// so this is a little on the wide side.
    private static let margin: CGFloat = 17.5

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
}

#Preview(as: .systemMedium) {
    HighlightsWidget()
} timeline: {
    HighlightEntry(date: .now, highlight: HighlightsTimeline.sample)
    HighlightEntry(date: .now, highlight: nil)
}
