import SwiftUI
import TexthyperKit

/// The line at the bottom of the article list, as in Mail: the library
/// coming in, when it last synced, or why it couldn't.
struct SyncStatusView: View {
    @Environment(AppModel.self) private var model

    /// Whether there is anything to show; the list hides its bottom bar otherwise.
    static func isVisible(for model: AppModel) -> Bool {
        model.pullProgress?.isLong == true || model.lastSyncError != nil || model.lastSyncedAt != nil
    }

    var body: some View {
        Group {
            if let progress = model.pullProgress, progress.isLong {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                    Text(Self.syncingText(progress))
                }
            } else if model.lastSyncError != nil {
                Label(model.isOffline ? "Offline" : "Couldn't sync", systemImage: model.isOffline ? "wifi.slash" : "exclamationmark.icloud")
            } else if let date = model.lastSyncedAt {
                TimelineView(.everyMinute) { context in
                    Text(Self.updatedText(date, now: context.date))
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .monospacedDigit()
        .accessibilityIdentifier("sync-status")
    }

    static func syncingText(_ progress: AppModel.PullProgress) -> String {
        guard progress.articles > 0 else { return "Syncing…" }
        return "Syncing… \(progress.articles.formatted()) " + (progress.articles == 1 ? "article" : "articles")
    }

    static func updatedText(_ date: Date, now: Date) -> String {
        if now.timeIntervalSince(date) < 60 { return "Updated just now" }
        return "Updated \(date.formatted(.relative(presentation: .named)))"
    }
}
