import SwiftUI
import TexthyperKit

/// Sidebar (sections), list, reader. On iPhone the three columns collapse
/// into a stack that opens on the list.
struct MainSplitView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Environment(ReaderSettings.self) private var readerSettings
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var section: LibrarySection? = .home
    @State private var selectedArticleID: String?
    @State private var articleToOpen: String?
    /// The highlight the article opens at, from the widget.
    @State private var highlightToOpen: String?
    /// The article opened from the widget and its highlight, until another article opens.
    @State private var openedAt: (articleID: String, highlightID: String)?
    @State private var columnVisibility: NavigationSplitViewVisibility = .doubleColumn
    @State private var compactColumn: NavigationSplitViewColumn = .content
    @State private var pagesFillWindow = false
    /// The article just archived from the reader, for the toast that undoes it.
    @State private var archivedID: String?

    var body: some View {
        splitView
            // Set here, not in the reader: a column of the split view has no say over it.
            .onPreferenceChange(PagesFillWindowKey.self) { pagesFillWindow = $0 }
            .statusBarHidden(pagesFillWindow)
            .persistentSystemOverlays(pagesFillWindow ? .hidden : .automatic)
            .overlay(alignment: .bottom) {
                VStack(spacing: 12) {
                    if let archivedID {
                        ArchivedToast { undoArchive(archivedID) }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .task(id: archivedID) {
                                try? await Task.sleep(for: .seconds(4))
                                guard !Task.isCancelled else { return }
                                withAnimation { self.archivedID = nil }
                            }
                    }
                    if showsNowPlaying {
                        NowPlayingBar(speaker: model.speaker) { model.open(articleID: $0) }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                // Clear of the list's bottom bar when it shows the sync status.
                .padding(.bottom, sizeClass == .compact ? 56 : 24)
                .animation(.smooth, value: showsNowPlaying)
            }
            .onAppear { if let id = model.initialArticleID { articleToOpen = id } }
            .onChange(of: model.openRequest, initial: true) { _, request in
                guard let request else { return }
                highlightToOpen = request.highlightID
                articleToOpen = request.articleID
                model.openRequest = nil
            }
            .onOpenURL { url in
                highlightToOpen = ArticleLink.highlightID(from: url)
                articleToOpen = ArticleLink.articleID(from: url)
            }
            .task(id: articleToOpen) {
                guard let id = articleToOpen else { return }
                // A saved article is waiting in the inbox; others come with the first sync.
                try? await model.engine.mergeInbox()
                for _ in 0 ..< 20 where (try? context.article(id: id)) == nil {
                    try? await Task.sleep(for: .milliseconds(250))
                    guard !Task.isCancelled else { return }
                }
                openedAt = highlightToOpen.map { (id, $0) }
                selectedArticleID = id
                compactColumn = .detail
                articleToOpen = nil
                highlightToOpen = nil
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
                ReaderView(articleID: selectedArticleID, highlightID: openedAt?.articleID == selectedArticleID ? openedAt?.highlightID : nil) { replacement in
                    // Not when the reader is already on its way out.
                    if self.selectedArticleID == selectedArticleID { self.selectedArticleID = replacement }
                } onArchived: {
                    closeArchived(selectedArticleID)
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
        .onChange(of: selectedArticleID) { _, id in
            if id != openedAt?.articleID { openedAt = nil }
            giveReaderTheWindow()
        }
        .onChange(of: readerSettings.twoPages) { _, _ in giveReaderTheWindow() }
        // Unfolded, or turned to landscape, with an article open.
        .onChange(of: readerSettings.twoPagesAvailable) { _, _ in giveReaderTheWindow() }
    }

    /// Reading aloud, with nothing under the bar it would cover: on a
    /// compact screen the reader's own bar is at the bottom, and its Listen
    /// button is the control there.
    private var showsNowPlaying: Bool {
        guard model.speaker.item != nil, !pagesFillWindow else { return false }
        return sizeClass != .compact || selectedArticleID == nil || compactColumn != .detail
    }

    /// Back to the list the article was opened from, which no longer shows it.
    private func closeArchived(_ id: String) {
        withAnimation {
            archivedID = id
            if columnVisibility == .detailOnly { columnVisibility = .doubleColumn }
        }
        selectedArticleID = nil
        compactColumn = .content
    }

    private func undoArchive(_ id: String) {
        if let article = try? context.article(id: id) { model.setArchived(article, false) }
        withAnimation { archivedID = nil }
    }

    /// Two pages want the whole window, one either side of the iPhone Duo's
    /// fold, so the list steps aside when an article opens. The sidebar
    /// button brings it back.
    private func giveReaderTheWindow() {
        guard selectedArticleID != nil, readerSettings.twoPages, readerSettings.twoPagesAvailable else { return }
        withAnimation { columnVisibility = .detailOnly }
    }
}

/// "Archived · Undo", over the list for a few seconds after archiving from the reader.
private struct ArchivedToast: View {
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Label("Archived", systemImage: "archivebox")
            Button("Undo", action: undo)
                .fontWeight(.semibold)
        }
        .font(.subheadline)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}
