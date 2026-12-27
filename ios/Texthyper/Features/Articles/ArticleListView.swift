import SwiftData
import SwiftUI
import TexthyperKit

struct ArticleListView: View {
    let section: LibrarySection
    @Binding var selectedArticleID: String?
    @AppStorage("articleSort") private var sort: ArticleSort = .newest
    @State private var searchText = ""
    @State private var limit = ArticleList.pageSize
    /// What the server's full-text search found for `searchText`: the store
    /// holds titles and excerpts, not the article text. Empty when offline,
    /// and the search is then the local one alone.
    @State private var foundOnServer: [String] = []
    @State private var foundFor = ""
    @Environment(AppModel.self) private var model

    var body: some View {
        ArticleList(section: section, sort: $sort, search: searchText, foundOnServer: foundOnServer, limit: $limit, selectedArticleID: $selectedArticleID)
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search")
            .onChange(of: searchText) { limit = ArticleList.pageSize }
            .onChange(of: sort) { limit = ArticleList.pageSize }
            .task(id: searchText) { await searchServer() }
    }

    /// Keeps the last answer while the next one is on its way, so the list
    /// doesn't empty and refill at every letter. Only while the text is the
    /// same search being typed: an answer to other words would show articles
    /// that don't match.
    private func searchServer() async {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        let continues = !query.isEmpty && !foundFor.isEmpty
            && (query.localizedStandardRange(of: foundFor)?.lowerBound == query.startIndex
                || foundFor.localizedStandardRange(of: query)?.lowerBound == foundFor.startIndex)
        if !continues { foundOnServer = [] }
        guard !query.isEmpty else { return }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        let found = try? await model.client.search(query)
        guard !Task.isCancelled else { return }
        foundOnServer = found?.map(\.id) ?? []
        foundFor = query
    }
}

/// The list itself. Its query is built from the section, sort, search and a
/// page limit that grows as the list scrolls: SwiftUI refetches the whole
/// result whenever any article changes, which over a library of thousands
/// took most of the main thread.
private struct ArticleList: View {
    static let pageSize = 200

    let section: LibrarySection
    @Binding var sort: ArticleSort
    let search: String
    let foundOnServer: [String]
    @Binding var limit: Int
    @Binding var selectedArticleID: String?

    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query private var articles: [Article]
    /// At most one: whether this account has saved anything itself.
    @Query private var savedByReader: [Article]
    @AppStorage("hidesSaveIntro") private var hidesSaveIntro = false

    @State private var isSelecting = false
    @State private var multiSelection = Set<String>()
    @State private var sheet: ArticleSheet?
    @State private var showingHowToSave = false

    init(section: LibrarySection, sort: Binding<ArticleSort>, search: String, foundOnServer: [String], limit: Binding<Int>, selectedArticleID: Binding<String?>) {
        self.section = section
        _sort = sort
        self.search = search
        self.foundOnServer = foundOnServer
        _limit = limit
        _selectedArticleID = selectedArticleID
        let inSection = section.predicate
        let trimmed = search.trimmingCharacters(in: .whitespaces)
        var descriptor: FetchDescriptor<Article>
        if trimmed.isEmpty {
            descriptor = FetchDescriptor(predicate: inSection, sortBy: sort.wrappedValue.descriptors)
        } else {
            let matching = Article.matching(trimmed, orIn: foundOnServer)
            descriptor = FetchDescriptor(
                predicate: #Predicate { inSection.evaluate($0) && matching.evaluate($0) },
                sortBy: sort.wrappedValue.descriptors
            )
        }
        descriptor.fetchLimit = limit.wrappedValue
        _articles = Query(descriptor)
        var saved = FetchDescriptor<Article>(predicate: #Predicate { !$0.isStarter })
        saved.fetchLimit = 1
        _savedByReader = Query(saved)
    }

    var body: some View {
        // Read once: every read of `articles` walks the whole result.
        let visible = articles
        Group {
            if isSelecting {
                List(selection: $multiSelection) {
                    rows(visible)
                }
                .environment(\.editMode, .constant(.active))
            } else {
                List(selection: $selectedArticleID) {
                    if showsSaveIntro, !visible.isEmpty {
                        SaveIntro(importURL: model.settings.importURL) {
                            showingHowToSave = true
                        } onDismiss: {
                            withAnimation { hidesSaveIntro = true }
                        }
                    }
                    rows(visible)
                }
                // A light fill, under text that keeps its colours.
                .tint(Color(.systemGray5))
            }
        }
        .listStyle(.plain)
        .overlay {
            if visible.isEmpty {
                if search.isEmpty {
                    emptyState
                } else {
                    ContentUnavailableView.search(text: search)
                }
            }
        }
        .refreshable {
            await model.sync()
        }
        .navigationTitle(section.title(in: context))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar(visible) }
        .toolbar(isSelecting || SyncStatusView.isVisible(for: model) ? .visible : .hidden, for: .bottomBar)
        .sheet(item: $sheet) { sheet in
            ArticleSheetView(sheet: sheet)
        }
        // Not on the empty state: the first save removes that while the clip still floats.
        .fullScreenCover(isPresented: $showingHowToSave) { HowToSaveView() }
        .onChange(of: isSelecting) { _, selecting in
            if !selecting { multiSelection.removeAll() }
        }
    }

    private func rows(_ articles: [Article]) -> some View {
        ForEach(articles) { article in
            ArticleRow(article: article)
                .tag(article.id)
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    Button {
                        model.toggleLike(article)
                    } label: {
                        Label(article.liked ? "Unlike" : "Like", systemImage: article.liked ? "heart.slash" : "heart")
                    }
                    .tint(.like)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button {
                        model.toggleArchived(article)
                    } label: {
                        Label(article.archived ? "Unarchive" : "Archive", systemImage: article.archived ? "tray.and.arrow.up" : "archivebox")
                    }
                    .tint(.inkFill)
                    Button(role: .destructive) {
                        model.delete(article)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                .contextMenu {
                    ArticleMenu(article: article, sheet: $sheet)
                }
                .onAppear {
                    if article.id == articles.last?.id, articles.count >= limit {
                        limit += Self.pageSize
                    }
                }
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ visibleArticles: [Article]) -> some ToolbarContent {
        if model.isBeta, !isSelecting {
            ToolbarItem(placement: .topBarTrailing) {
                BetaFeedbackButton()
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if isSelecting {
                Button("Done") { isSelecting = false }
            } else {
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(ArticleSort.allCases) { sort in
                            Text(sort.title).tag(sort)
                        }
                    }
                    .pickerStyle(.menu)
                    Button {
                        isSelecting = true
                    } label: {
                        Label("Select", systemImage: "checkmark.circle")
                    }
                    Button {
                        Task { await model.sync() }
                    } label: {
                        Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
            }
        }
        if isSelecting {
            ToolbarItemGroup(placement: .bottomBar) {
                let selected = visibleArticles.filter { multiSelection.contains($0.id) }
                // A folder or tag lists archived articles too: when only those are picked, the button unarchives.
                let unarchives = !selected.isEmpty && selected.allSatisfy(\.archived)
                Button {
                    model.patch(selected, ArticlePatch(archived: !unarchives))
                    isSelecting = false
                } label: {
                    Label(unarchives ? "Unarchive" : "Archive", systemImage: "archivebox")
                }
                .disabled(selected.isEmpty)
                Spacer()
                Button {
                    model.patch(selected, ArticlePatch(liked: true))
                    isSelecting = false
                } label: {
                    Label("Like", systemImage: "heart")
                }
                .disabled(selected.isEmpty)
                Spacer()
                Button {
                    sheet = .move(selected)
                } label: {
                    Label("Move", systemImage: "folder")
                }
                .disabled(selected.isEmpty)
                Spacer()
                Button {
                    sheet = .tags(selected)
                } label: {
                    Label("Tag", systemImage: "tag")
                }
                .disabled(selected.isEmpty)
                Spacer()
                Button(role: .destructive) {
                    model.delete(selected)
                    isSelecting = false
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .disabled(selected.isEmpty)
            }
        } else {
            ToolbarItem(placement: .status) {
                SyncStatusView()
                    .fixedSize()
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    private var emptyState: some View {
        Group {
            if let progress = model.pullProgress, model.isFirstSync {
                ContentUnavailableView {
                    Label("Syncing your library", systemImage: "arrow.triangle.2.circlepath")
                } description: {
                    Text(progress.articles > 0 ? "\(progress.articles.formatted()) articles so far" : "Your articles will appear here in a moment.")
                        .monospacedDigit()
                }
                .accessibilityIdentifier("first-sync")
            } else {
                sectionEmptyState
            }
        }
    }

    /// Only once a sync has shown the account has nothing but its starter
    /// articles: before that, the library may not have arrived (offline, a failed pull).
    private var offersImport: Bool {
        savedByReader.isEmpty && model.lastSyncedAt != nil
    }

    /// Above the starter articles, until the first save.
    private var showsSaveIntro: Bool {
        section == .home && search.isEmpty && offersImport && !hidesSaveIntro
    }

    private var sectionEmptyState: some View {
        Group {
            switch section {
            case .home:
                ContentUnavailableView {
                    Label("Nothing to read", systemImage: "tray")
                } description: {
                    Text("Save a link from Safari's share sheet or tap + to add one.")
                    if offersImport {
                        Text("Coming from Pocket, Instapaper, or another app? Bring your library with you.")
                    }
                } actions: {
                    Button("Show Me How") { showingHowToSave = true }
                        .buttonStyle(.borderedProminent)
                        .tint(.inkFill)
                        .accessibilityIdentifier("how-to-save")
                    if offersImport {
                        Link("Import Your Library", destination: model.settings.importURL)
                            .accessibilityIdentifier("import-library")
                    }
                }
            case .liked:
                ContentUnavailableView("No liked articles", systemImage: "heart", description: Text("Swipe right on an article to like it."))
            case .archive:
                ContentUnavailableView("Archive is empty", systemImage: "archivebox", description: Text("Swipe left on an article to archive it."))
            default:
                ContentUnavailableView("No articles", systemImage: section.systemImage)
            }
        }
    }
}

/// How to save the first article, above the ones the account came with.
private struct SaveIntro: View {
    let importURL: URL
    let onShow: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Save your first article")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Dismiss", systemImage: "xmark", action: onDismiss)
                    .labelStyle(.iconOnly)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .buttonStyle(.borderless)
            }
            Text("Open a page in Safari, tap Share and choose Texthyper.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) { actions }
                VStack(alignment: .leading, spacing: 12) { actions }
            }
            .padding(.top, 10)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 20))
        .listRowSeparator(.hidden)
        .selectionDisabled()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("save-intro")
    }

    @ViewBuilder
    private var actions: some View {
        Button("Show Me How", action: onShow)
            .buttonStyle(.borderedProminent)
            .tint(.inkFill)
            .accessibilityIdentifier("how-to-save")
        Link("Import Your Library", destination: importURL)
            .font(.subheadline.weight(.medium))
            .buttonStyle(.borderless)
            .tint(.primary)
            .accessibilityIdentifier("import-library")
    }
}

/// Actions on one article, shared by the context menu and the reader toolbar.
struct ArticleMenu: View {
    let article: Article
    @Binding var sheet: ArticleSheet?
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            model.toggleLike(article)
        } label: {
            Label(article.liked ? "Unlike" : "Like", systemImage: article.liked ? "heart.fill" : "heart")
        }
        Button {
            model.toggleArchived(article)
        } label: {
            Label(article.archived ? "Move to Home" : "Archive", systemImage: article.archived ? "tray.and.arrow.up" : "archivebox")
        }
        Button {
            sheet = .move([article])
        } label: {
            Label("Move to Folder", systemImage: "folder")
        }
        Button {
            sheet = .tags([article])
        } label: {
            Label("Tags", systemImage: "tag")
        }
        Button {
            sheet = .rename(article)
        } label: {
            Label("Edit Title", systemImage: "pencil")
        }
        Divider()
        if let url = URL(string: article.url) {
            Button {
                openURL(url)
            } label: {
                Label("Open in Browser", systemImage: "safari")
            }
            ShareLink(item: url) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
        Button {
            sheet = .report(article)
        } label: {
            Label("Report a Problem", systemImage: "flag")
        }
        Divider()
        Button(role: .destructive) {
            model.delete(article)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}
