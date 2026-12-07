import Foundation
import Synchronization

/// Articles the share extension saved on the server, left in the app group
/// for the app to show without waiting for its next pull. The extension
/// doesn't write them into the store itself: the app's open queries don't see
/// another process's changes to it.
public struct SavedInbox: Sendable {
    public let root: URL

    public init(root: URL = AppGroup.containerURL.appending(path: "SavedInbox")) {
        self.root = root
    }

    public static func temporary() -> SavedInbox {
        SavedInbox(root: FileManager.default.temporaryDirectory.appending(path: "TexthyperInbox-\(UUID().uuidString)"))
    }

    public func add(_ article: ArticleDTO) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try APIJSON.encoder.encode(article).write(to: root.appending(path: "\(article.id).json"), options: .atomic)
    }

    /// The articles waiting, oldest save first, removing them from the inbox.
    public func drain() -> [ArticleDTO] {
        let files = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            defer { try? FileManager.default.removeItem(at: file) }
            return (try? Data(contentsOf: file)).flatMap { try? APIJSON.decoder.decode(ArticleDTO.self, from: $0) }
        }.sorted { $0.savedAt < $1.savedAt }
    }

    public func deleteAll() {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: Telling a running app

    private static let notificationName = "com.texthyper.saved"

    /// Reaches the app when it is running (beside Safari on an iPad). A
    /// suspended app syncs when it comes back.
    public static func notifyApp() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(notificationName as CFString), nil, nil, true
        )
    }

    /// Runs the handler for every save while the app runs; registered once, for good.
    public static func observe(_ handler: @escaping @Sendable () -> Void) {
        Self.handler.withLock { $0 = handler }
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil,
            { _, _, _, _, _ in SavedInbox.handler.withLock { $0 }?() },
            notificationName as CFString, nil, .deliverImmediately
        )
    }

    private static let handler = Mutex<(@Sendable () -> Void)?>(nil)
}
