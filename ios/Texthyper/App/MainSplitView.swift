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
    /// The list was brought back beside an open article, so the next one
    /// opens with it there too. Until then the reader has the window.
    @AppStorage("reader.listBeside") private var listBeside = false
    @State private var pagesFillWindow = false
    /// What the home indicator takes of the window.
    @State private var homeIndicatorInset: CGFloat = 0
    @State private var listBottom = ColumnBottom()
    @State private var readerBottom = ColumnBottom()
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
                .padding(.bottom, bottomPadding)
                .ignoresSafeArea(.container, edges: .bottom)
                .animation(.smooth, value: showsNowPlaying)
                .animation(.smooth, value: bottomPadding)
            }
            .background {
                Color.clear
                    .ignoresSafeArea(.keyboard)
                    .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { homeIndicatorInset = $0 }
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
            Group {
                if let section {
                    if section == .notes {
                        NotesListView(selectedArticleID: selectedArticleID)
                    } else {
                        ArticleListView(section: section, selectedArticleID: $selectedArticleID)
                            .id(section)
                    }
                } else {
                    ContentUnavailableView("Choose a section", systemImage: "sidebar.left")
                }
            }
            .reportsBottom(to: $listBottom)
        } detail: {
            Group {
                if let selectedArticleID {
                    ReaderView(articleID: selectedArticleID, highlightID: openedAt?.articleID == selectedArticleID ? openedAt?.highlightID : nil) { replacement in
                        // Not when the reader is already on its way out.
                        if self.selectedArticleID == selectedArticleID { self.selectedArticleID = replacement }
                    } onArchived: {
                        closeArchived(selectedArticleID)
                    }
                        .id(selectedArticleID)
                        .toolbar {
                            if isPad, sizeClass == .regular, columnVisibility != .detailOnly {
                                ToolbarItem(placement: .topBarLeading) {
                                    Button {
                                        if !twoPagesWanted { listBeside = false }
                                        withAnimation { columnVisibility = .detailOnly }
                                    } label: {
                                        Label("Hide List", systemImage: "arrow.up.left.and.arrow.down.right")
                                    }
                                }
                            }
                        }
                } else {
                    ContentUnavailableView("Select an article", systemImage: "doc.text")
                }
            }
            .reportsBottom(to: $readerBottom)
        }
        .onChange(of: section) { _, _ in
            selectedArticleID = nil
        }
        .onGeometryChange(for: Bool.self) { ReaderSettings.fitsTwoPages(ReaderSettings.fullSize($0)) } action: {
            readerSettings.twoPagesAvailable = $0
        }
        .onChange(of: selectedArticleID) { _, id in
            if id != openedAt?.articleID { openedAt = nil }
            if id == nil {
                showList()
            } else if twoPagesWanted || oneColumnTakesWindow {
                giveReaderTheWindow()
            }
        }
        .onChange(of: twoPagesWanted) { _, wanted in
            if wanted {
                giveReaderTheWindow()
            } else if listBeside {
                showList()
            }
        }
        // Unfolded, or a window made wider, with an article open. Going back
        // to the notes keeps the article selected, so ask which column shows.
        .onChange(of: sizeClass) { _, _ in
            if twoPagesWanted || (oneColumnTakesWindow && compactColumn == .detail) { giveReaderTheWindow() }
        }
        .onChange(of: columnVisibility) { _, visibility in
            // Two pages always take the window, so showing the list over them says nothing.
            guard isPad, visibility != .detailOnly, selectedArticleID != nil, sizeClass == .regular, !twoPagesWanted else { return }
            listBeside = true
        }
    }

    /// Two pages have the whole window to themselves.
    private var showsNowPlaying: Bool {
        model.speaker.item != nil && !pagesFillWindow
    }

    /// Just above the bottom bars and keyboard of the columns on screen, or
    /// without any, as low as the system's own floating bars.
    private var bottomPadding: CGFloat {
        let inset = [listBottom, readerBottom].filter(\.isOnScreen).map(\.inset).max() ?? 0
        return inset > homeIndicatorInset ? inset + 8 : 20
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

    private var twoPagesWanted: Bool { readerSettings.twoPages && readerSettings.twoPagesAvailable }
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var oneColumnTakesWindow: Bool { isPad && !listBeside }

    /// The list steps aside when an article opens, and the sidebar button
    /// brings it back. Two pages always want the whole window, one either
    /// side of the iPhone Duo's fold; one column on an iPad keeps the list
    /// beside it once it was brought back (`listBeside`). A compact window shows one
    /// column at a time and has no list to hide.
    private func giveReaderTheWindow() {
        guard selectedArticleID != nil, sizeClass == .regular else { return }
        withAnimation { columnVisibility = .detailOnly }
    }

    private func showList() {
        guard columnVisibility == .detailOnly else { return }
        withAnimation { columnVisibility = .doubleColumn }
    }
}

/// What bars, keyboard and home indicator take from the bottom of a column.
private struct ColumnBottom {
    var isOnScreen = false
    var inset: CGFloat = 0
}

private extension View {
    func reportsBottom(to column: Binding<ColumnBottom>) -> some View {
        onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { column.wrappedValue.inset = $0 }
            .onAppear { column.wrappedValue.isOnScreen = true }
            .onDisappear { column.wrappedValue.isOnScreen = false }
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
