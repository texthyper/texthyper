import Foundation
import SwiftData

public enum Store {
    /// The store lives in the app group so the share extension can queue saves
    /// into it while offline.
    public static func sharedContainer() throws -> ModelContainer {
        let url = AppGroup.containerURL.appending(path: "Texthyper.store")
        let configuration = ModelConfiguration(url: url)
        return try ModelContainer(for: SwiftData.Schema(TexthyperSchema.models), configurations: configuration)
    }

    public static func inMemoryContainer() throws -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: SwiftData.Schema(TexthyperSchema.models), configurations: configuration)
    }

    /// Wipes every local record. Used on sign-out and on a failed migration.
    public static func reset(_ context: ModelContext) throws {
        try context.delete(model: Article.self)
        try context.delete(model: Highlight.self)
        try context.delete(model: Folder.self)
        try context.delete(model: Tag.self)
        try context.delete(model: PendingChange.self)
        try context.delete(model: SyncState.self)
        try context.save()
    }
}

public extension ModelContext {
    func article(id: String) throws -> Article? {
        var descriptor = FetchDescriptor<Article>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }

    func highlight(id: String) throws -> Highlight? {
        var descriptor = FetchDescriptor<Highlight>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }

    func highlights(articleID: String) throws -> [Highlight] {
        try fetch(FetchDescriptor<Highlight>(
            predicate: #Predicate { $0.articleID == articleID },
            sortBy: [SortDescriptor(\.positionStart)]
        ))
    }

    func folder(id: String) throws -> Folder? {
        var descriptor = FetchDescriptor<Folder>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }

    func tag(name: String) throws -> Tag? {
        var descriptor = FetchDescriptor<Tag>(predicate: #Predicate { $0.name == name })
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }

    func pendingChanges() throws -> [PendingChange] {
        try fetch(FetchDescriptor<PendingChange>(sortBy: [SortDescriptor(\.createdAt)]))
    }

    func pendingChanges(targetID: String) throws -> [PendingChange] {
        try fetch(FetchDescriptor<PendingChange>(
            predicate: #Predicate { $0.targetID == targetID },
            sortBy: [SortDescriptor(\.createdAt)]
        ))
    }

    func syncState() throws -> SyncState {
        var descriptor = FetchDescriptor<SyncState>()
        descriptor.fetchLimit = 1
        if let state = try fetch(descriptor).first {
            return state
        }
        let state = SyncState()
        insert(state)
        return state
    }
}
