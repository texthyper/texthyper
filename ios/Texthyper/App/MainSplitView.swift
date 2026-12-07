import SwiftUI
import TexthyperKit

/// Sidebar (sections), list, reader. On iPhone the three columns collapse
/// into a stack that opens on the list.
struct MainSplitView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Environment(ReaderSettings.self) private var readerSettings
    @State private var section: LibrarySection? = .home
    @State private var selectedArticleID: String?
    @State private var articleToOpen: String?
    @State private var columnVisibility: NavigationSplitViewVisibility = .doubleColumn
    @State private var compactColumn: NavigationSplitViewColumn = .content
    @State private var pagesFillWindow = false

    var body: some View {
        splitView
            // Set here, not in the reader: a column of the split view has no say over it.
            .onPreferenceChange(PagesFillWindowKey.self) { pagesFillWindow = $0 }
            .statusBarHidden(pagesFillWindow)
            .persistentSystemOverlays(pagesFillWindow ? .hidden : .automatic)
            .onAppear { if let id = model.initialArticleID { articleToOpen = id } }
            .onOpenURL { articleToOpen = ArticleLink.articleID(from: $0) }
            .task(id: articleToOpen) {
                guard let id = articleToOpen else { return }
                // A saved article is waiting in the inbox; others come with the first sync.
                try? await model.engine.mergeInbox()
                for _ in 0 ..< 20 where (try? context.article(id: id)) == nil {
                    try? await Task.sleep(for: .milliseconds(250))
                    guard !Task.isCancelled else { return }
                }
                selectedArticleID = id
                compactColumn = .detail
                articleToOpen = nil
            }
    }

    private var splitView: some View {
        NavigationSplitView(columnVisibility: $columnVisibility, preferredCompactColumn: $compactColumn) {
            SectionsView(selection: $section)
        } content: {
            if let section {
                if section == .notes {
                    NotesListView(selectedArticleID: $selectedArticleID)
                } else {
                    ArticleListView(section: section, selectedArticleID: $selectedArticleID)
                        .id(section)
                }
            } else {
                ContentUnavailableView("Choose a section", systemImage: "sidebar.left")
            }
        } detail: {
            if let selectedArticleID {
                ReaderView(articleID: selectedArticleID) { replacement in
                    // Not when the reader is already on its way out.
                    if self.selectedArticleID == selectedArticleID { self.selectedArticleID = replacement }
                }
                    .id(selectedArticleID)
            } else {
                ContentUnavailableView("Select an article", systemImage: "doc.text")
            }
        }
        .onChange(of: section) { _, _ in
            selectedArticleID = nil
        }
        .onGeometryChange(for: Bool.self) { ReaderSettings.fitsTwoPages(ReaderSettings.fullSize($0)) } action: {
            readerSettings.twoPagesAvailable = $0
        }
        .onChange(of: selectedArticleID) { _, _ in giveReaderTheWindow() }
        .onChange(of: readerSettings.twoPages) { _, _ in giveReaderTheWindow() }
        // Unfolded, or turned to landscape, with an article open.
        .onChange(of: readerSettings.twoPagesAvailable) { _, _ in giveReaderTheWindow() }
    }

    /// Two pages want the whole window, one either side of the iPhone Duo's
    /// fold, so the list steps aside when an article opens. The sidebar
    /// button brings it back.
    private func giveReaderTheWindow() {
        guard selectedArticleID != nil, readerSettings.twoPages, readerSettings.twoPagesAvailable else { return }
        withAnimation { columnVisibility = .detailOnly }
    }
}
