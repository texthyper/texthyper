import Foundation
import SwiftData
import TexthyperKit

/// What the sidebar lists and the article list filters by.
enum LibrarySection: Hashable, Identifiable {
    case home
    case liked
    case archive
    case notes
    case folder(id: String)
    case tag(name: String)

    var id: String {
        switch self {
        case .home: "home"
        case .liked: "liked"
        case .archive: "archive"
        case .notes: "notes"
        case let .folder(id): "folder-\(id)"
        case let .tag(name): "tag-\(name)"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .liked: "heart"
        case .archive: "archivebox"
        case .notes: "highlighter"
        case .folder: "folder"
        case .tag: "tag"
        }
    }

    func title(in context: ModelContext) -> String {
        switch self {
        case .home: "Home"
        case .liked: "Liked"
        case .archive: "Archive"
        case .notes: "Notes"
        case let .folder(id): (try? context.folder(id: id))?.name ?? "Folder"
        case let .tag(name): name
        }
    }

    func contains(_ article: Article) -> Bool {
        switch self {
        case .home: !article.archived
        case .liked: article.liked
        case .archive: article.archived
        case .notes: article.highlightCount > 0
        case let .folder(id): article.folderID == id && !article.archived
        case let .tag(name): article.tags.contains(name)
        }
    }

    var predicate: Predicate<Article> {
        switch self {
        case .home:
            return #Predicate { !$0.archived }
        case .liked:
            return #Predicate { $0.liked }
        case .archive:
            return #Predicate { $0.archived }
        case .notes:
            return #Predicate { $0.highlightCount > 0 }
        case let .folder(id):
            return #Predicate { $0.folderID == id && !$0.archived }
        case let .tag(name):
            return Article.tagged(name)
        }
    }
}

/// How many articles each section holds (Notes: how many highlights, as on
/// the web), counted in one pass on a background
/// context. Counting in the sidebar's body filtered the whole library on the
/// main thread once per row, on every change to any article.
struct LibraryCounts: Sendable {
    private var counts: [LibrarySection: Int] = [:]

    subscript(section: LibrarySection) -> Int {
        counts[section] ?? 0
    }

    static func count(in container: ModelContainer) async -> LibraryCounts {
        await Task.detached(priority: .utility) {
            let context = ModelContext(container)
            var descriptor = FetchDescriptor<Article>()
            descriptor.propertiesToFetch = [\.archived, \.liked, \.highlightCount, \.folderID, \.tags]
            guard let articles = try? context.fetch(descriptor) else { return LibraryCounts() }
            var result = LibraryCounts()
            for article in articles {
                var sections: [LibrarySection] = [.home, .liked, .archive, .notes]
                if let folderID = article.folderID { sections.append(.folder(id: folderID)) }
                sections += Set(article.tags).map { .tag(name: $0) }
                for section in sections where section.contains(article) {
                    result.counts[section, default: 0] += section == .notes ? article.highlightCount : 1
                }
            }
            return result
        }.value
    }
}

enum ArticleSort: String, CaseIterable, Identifiable {
    case newest, oldest, longest, shortest

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newest: "Newest"
        case .oldest: "Oldest"
        case .longest: "Longest"
        case .shortest: "Shortest"
        }
    }

    var descriptors: [SortDescriptor<Article>] {
        switch self {
        case .newest: [SortDescriptor(\.savedAt, order: .reverse)]
        case .oldest: [SortDescriptor(\.savedAt, order: .forward)]
        case .longest: [SortDescriptor(\.wordCount, order: .reverse), SortDescriptor(\.savedAt, order: .reverse)]
        case .shortest: [SortDescriptor(\.wordCount, order: .forward), SortDescriptor(\.savedAt, order: .reverse)]
        }
    }
}
