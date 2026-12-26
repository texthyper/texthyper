import ImageIO
import SwiftUI
import TexthyperKit

struct ArticleRow: View {
    let article: Article
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var thumbnailSize: CGFloat { sizeClass == .regular ? 56 : 64 }

    /// Fixed label colours: the hierarchical ones turn white in a selected row.
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(source)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color(.secondaryLabel))
                    .lineLimit(1)
                Text(article.title)
                    .font(.literata(19, relativeTo: .headline).weight(.semibold))
                    .tracking(-0.2)
                    .foregroundStyle(Color(.label))
                    .lineLimit(2)
                if let excerpt = article.excerpt, !excerpt.isEmpty {
                    Text(excerpt)
                        .font(.subheadline)
                        .foregroundStyle(Color(.secondaryLabel))
                        .lineLimit(2)
                }
                if status != nil || article.highlightCount > 0 {
                    footer
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
            thumbnail
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var source: String {
        guard let author = article.author, !author.isEmpty else { return article.domain }
        return "\(article.domain) · \(author)"
    }

    /// The bar goes first when they don't all fit.
    private var footer: some View {
        ViewThatFits(in: .horizontal) {
            footer(showsProgress: isInProgress)
            footer(showsProgress: false)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(Color(.secondaryLabel))
        .lineLimit(1)
    }

    private func footer(showsProgress: Bool) -> some View {
        HStack(spacing: 8) {
            if article.isPending {
                ProgressView().controlSize(.mini).accessibilityHidden(true)
            }
            if let status {
                status
            }
            if showsProgress {
                ProgressBar(fraction: article.progressFraction)
            }
            if article.highlightCount > 0 {
                Text("^[\(article.highlightCount) Note](inflect: true)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.noteInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.note, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
    }

    private var status: Text? {
        if article.isPending {
            return Text("Downloading…")
        } else if article.isFailed {
            return Text(article.failureReason ?? "Couldn't save").foregroundStyle(.red)
        }
        let length = article.readingMinutes.map { Text(isInProgress ? "\(article.minutesLeft ?? $0) of \($0) min left" : "\($0) min") }
        guard !article.hasContent else { return length }
        let cloud = Text(Image(systemName: "icloud.and.arrow.down"))
        return length.map { $0 + Text(" ") + cloud } ?? cloud
    }

    private var isInProgress: Bool {
        article.progressFraction > 0.02 && article.progressFraction < 0.98
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let thumbnailURL = article.thumbnailURL, let url = URL(string: thumbnailURL) {
            ArticleImage(articleID: article.id, remoteURL: url, storage: model.storage)
                .frame(width: thumbnailSize, height: thumbnailSize)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

private struct ProgressBar: View {
    let fraction: Double

    var body: some View {
        Capsule()
            .fill(Color(.systemFill))
            .overlay(alignment: .leading) {
                Capsule().fill(Color(.label)).frame(width: 44 * fraction)
            }
            .frame(width: 44, height: 5)
            .accessibilityHidden(true)
    }
}

/// The offline copy when it exists, the network otherwise.
struct ArticleImage: View {
    let articleID: String
    let remoteURL: URL
    let storage: ArticleStorage

    @State private var offline: Thumbnails.Result?

    var body: some View {
        let result = offline ?? Thumbnails.cached(articleID: articleID, remoteURL: remoteURL)
        Group {
            switch result {
            case let .image(image):
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            case .missing:
                AsyncImage(url: remoteURL) { phase in
                    switch phase {
                    case let .success(image):
                        image.resizable().scaledToFill()
                    default:
                        Color(.secondarySystemFill)
                    }
                }
            case nil:
                Color(.secondarySystemFill)
            }
        }
        .task(id: remoteURL) {
            guard result == nil else { return }
            offline = await Thumbnails.load(articleID: articleID, remoteURL: remoteURL, storage: storage)
        }
    }
}

/// Offline thumbnails for the list, read and downsampled off the main thread
/// and kept in memory. Rows used to read the image manifest and decode the
/// full-size image on the main thread every time they updated.
enum Thumbnails {
    enum Result: Equatable {
        case image(UIImage)
        /// No offline copy (yet): show the remote image.
        case missing
    }

    private final class Box {
        let result: Result
        init(_ result: Result) { self.result = result }
    }

    /// Thread-safe, though not marked Sendable.
    private nonisolated(unsafe) static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.countLimit = 300
        return cache
    }()

    private static let maxPixelSize = 256

    static func cached(articleID: String, remoteURL: URL) -> Result? {
        cache.object(forKey: key(articleID, remoteURL))?.result
    }

    static func load(articleID: String, remoteURL: URL, storage: ArticleStorage) async -> Result {
        let key = key(articleID, remoteURL)
        let result = await Task.detached(priority: .userInitiated) { () -> Result in
            guard let name = storage.imageManifest(articleID: articleID)[remoteURL.absoluteString],
                  let source = CGImageSourceCreateWithURL(storage.imageURL(articleID: articleID, fileName: name) as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceCreateThumbnailWithTransform: true,
                      kCGImageSourceShouldCacheImmediately: true,
                      kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                  ] as CFDictionary)
            else {
                return .missing
            }
            return .image(UIImage(cgImage: image))
        }.value
        // A missing copy may arrive with the next sync; only remember images.
        if case .image = result {
            cache.setObject(Box(result), forKey: key)
        }
        return result
    }

    private static func key(_ articleID: String, _ remoteURL: URL) -> NSString {
        "\(articleID)|\(remoteURL.absoluteString)" as NSString
    }
}
