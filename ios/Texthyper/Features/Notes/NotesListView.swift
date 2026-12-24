import SwiftData
import SwiftUI
import TexthyperKit

/// Every highlight in the account, newest first, grouped by article.
struct NotesListView: View {
    /// The article open beside the list, whose highlights are marked.
    let selectedArticleID: String?
    @Query(sort: \Highlight.createdAt, order: .reverse) private var highlights: [Highlight]
    @Query(filter: #Predicate<Article> { $0.highlightCount > 0 }) private var articles: [Article]
    @Environment(AppModel.self) private var model

    private var groups: [(article: Article, highlights: [Highlight])] {
        let byID = Dictionary(uniqueKeysWithValues: articles.map { ($0.id, $0) })
        var order: [String] = []
        var grouped: [String: [Highlight]] = [:]
        for highlight in highlights {
            if grouped[highlight.articleID] == nil { order.append(highlight.articleID) }
            grouped[highlight.articleID, default: []].append(highlight)
        }
        return order.compactMap { id in
            guard let article = byID[id] else { return nil }
            return (article, grouped[id] ?? [])
        }
    }

    var body: some View {
        List {
            ForEach(groups, id: \.article.id) { group in
                Section {
                    ForEach(group.highlights) { highlight in
                        Button {
                            model.open(articleID: group.article.id, highlightID: highlight.id)
                        } label: {
                            HighlightSummaryRow(highlight: highlight)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(group.article.id == selectedArticleID ? Color(.systemFill) : nil)
                            .swipeActions {
                                Button(role: .destructive) {
                                    model.delete(highlight)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(group.article.title).font(.literata(16, relativeTo: .subheadline).weight(.semibold)).foregroundStyle(.primary)
                        Text(group.article.domain).font(.caption)
                    }
                    .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if highlights.isEmpty {
                ContentUnavailableView("No notes yet", systemImage: "highlighter", description: Text("Select text in an article to highlight it."))
            }
        }
        .navigationTitle("Notes")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.sync() }
    }
}

struct HighlightSummaryRow: View {
    let highlight: Highlight

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(highlight.quoteExact)
                .font(.body)
                .padding(.leading, 10)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1.5).fill(HighlightColor(highlight.color).swatch).frame(width: 3)
                }
            if let comment = highlight.comment, !comment.isEmpty {
                Text(comment)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 10)
            }
        }
        .padding(.vertical, 4)
    }
}
