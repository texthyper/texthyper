import AppIntents
import SwiftData
import SwiftUI
import TexthyperKit

struct ReaderView: View {
    let articleID: String
    /// Open at this highlight instead of where reading left off (from the widget).
    let highlightID: String?
    /// An article saved offline has its server id now.
    private let onReplaced: (String) -> Void
    /// Archiving closes the article and goes back to the list.
    private let onArchived: () -> Void

    @Environment(AppModel.self) private var model
    @Environment(ReaderSettings.self) private var settings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query private var articles: [Article]
    @Query private var highlights: [Highlight]

    @State private var controller = ReaderController()
    /// The full document, built once per load. Not derived in `body`: every
    /// progress save while scrolling re-evaluates the view, and rebuilding the
    /// page there (disk read, image rewriting over the whole article) made the
    /// scroll stutter. Later settings changes go through `pushSettings`.
    @State private var pageHTML: String?
    @State private var loadError: String?
    @State private var paintResults: [String: ReaderController.PaintResult] = [:]
    @State private var paintedIDs: Set<String> = []
    @State private var paintedSignature: [String]?
    /// With highlighting on lift, the passage being selected with a long
    /// press and the handles. It is a highlight in all but name: it shows in
    /// the highlight colour and is stored as one when the selection ends.
    /// (Not sooner, because painting the mark under a live selection would
    /// take the selection handles away.)
    @State private var pendingSelection: ReaderController.Selection?
    /// The highlight that was tapped.
    @State private var focusedHighlight: Highlight?
    /// Where the tapped highlight is on screen, for its toolbar.
    @State private var toolbarAnchor: CGRect?
    @State private var isScrolling = false
    @State private var selectionEndedAt = Date.distantPast
    @State private var touchedAt = Date.distantPast
    /// A double tap that was let go still reports its taps; they are not a
    /// request to show or hide the bar.
    @State private var ignoreTapsUntil = Date.distantPast
    /// The colour of the next highlight: the last one picked.
    @AppStorage("reader.highlightColor") private var highlightColor = "yellow"
    @AppStorage(ReaderSettings.highlightOnLiftKey) private var highlightOnLift = false
    @AppStorage(ReaderSettings.selectionIntroSeenKey) private var selectionIntroSeen = false
    @State private var showingSelectionIntro = false
    /// The bottom bar steps aside while reading down and comes back with a
    /// tap, a scroll back up, or the end of the article.
    @State private var barHidden = false
    @State private var lookingUp: LookUpTerm?
    /// The highlight whose note is being written. Wrapped so the sheet keeps
    /// its identity when a sync gives a new highlight its server id; keyed on
    /// the highlight itself, the editor closed and reopened empty mid-sentence.
    @State private var editingNote: NoteTarget?
    @State private var showingTextSettings = false
    @State private var showingHighlights = false
    @State private var sheet: ArticleSheet?
    @State private var showingAsk = false
    @State private var translating: Translating?
    /// The article's language, when the reader may want it translated.
    @State private var foreignLanguage: Locale.Language?
    /// The article as plain text, made once per page for the menu's Translate.
    @State private var articleText: ArticleText?
    @AppStorage(ReaderSettings.keyPointsKey) private var keyPointsOn = false
    @AppStorage(ArticleSpeaker.enabledKey) private var listenOn = false
    @State private var showingKeyPoints = false
    /// Ask opens once the key points sheet has gone, as one sheet can't open over another.
    @State private var askAfterKeyPoints = false
    @State private var restoredPosition = false
    @State private var shownID: PersistentIdentifier?
    @State private var shownURL: String?
    /// The room the reader has, bars and panels aside.
    @State private var size = CGSize.zero

    init(articleID: String, highlightID: String? = nil, onReplaced: @escaping (String) -> Void = { _ in }, onArchived: @escaping () -> Void = {}) {
        self.articleID = articleID
        self.highlightID = highlightID
        self.onReplaced = onReplaced
        self.onArchived = onArchived
        _articles = Query(filter: #Predicate<Article> { $0.id == articleID })
        _highlights = Query(filter: #Predicate<Highlight> { $0.articleID == articleID }, sort: \Highlight.positionStart)
    }

    private var article: Article? { articles.first }

    /// Where an article saved offline went when its upload gave it another
    /// id: the same record, or the one the server already had for its address.
    private var replacement: Article? {
        guard articleID.hasPrefix(Highlight.localIDPrefix), let shownID, let shownURL else { return nil }
        let same = FetchDescriptor<Article>(predicate: #Predicate { $0.persistentModelID == shownID })
        let known = FetchDescriptor<Article>(predicate: #Predicate { $0.url == shownURL })
        return (try? context.fetch(same))?.first ?? (try? context.fetch(known))?.first
    }
    private var theme: ReaderSettings.Theme { settings.resolvedTheme(colorScheme: colorScheme) }
    /// Two pages side by side: when asked for and the reader has the width
    /// (not with the list or the highlights column beside it on an iPhone Duo).
    private var twoPages: Bool { settings.twoPages && ReaderSettings.fitsTwoPages(size) }
    /// The pages are showing and the bars are out of their way. Only then:
    /// a reader with nothing to read yet keeps its bars, the way out.
    private var pagesFillWindow: Bool { twoPages && barHidden && pageHTML != nil && article != nil }

    /// The flag, but only true in the given width, so the two presentations
    /// of a panel (inspector or popover where there is room, sheet on a
    /// compact screen) never show at the same time.
    private func presented(_ flag: Binding<Bool>, inSizeClass wanted: UserInterfaceSizeClass) -> Binding<Bool> {
        Binding(
            get: { flag.wrappedValue && (sizeClass == .compact) == (wanted == .compact) },
            set: { flag.wrappedValue = $0 }
        )
    }

    private var highlightsPanel: some View {
        HighlightsPanel(highlights: highlights, results: paintResults) { highlight in
            controller.scrollToHighlight(highlight.id)
            if sizeClass == .compact { showingHighlights = false }
        } onEdit: { highlight in
            editingNote = NoteTarget(highlight: highlight)
        } onDelete: { highlight in
            model.delete(highlight)
        }
    }

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()
            if let article {
                content(for: article)
            } else {
                ContentUnavailableView("Article removed", systemImage: "trash")
            }
        }
        // Bars and all, so that hiding them can't change whether two pages fit.
        .onGeometryChange(for: CGSize.self) { ReaderSettings.fullSize($0) } action: { size = $0 }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .toolbar(sizeClass == .compact && !barHidden ? .visible : .hidden, for: .bottomBar)
        // Two pages have the whole window, as a book has the whole table: the
        // bars come over them with a tap and go again with the next.
        .toolbar(pagesFillWindow ? .hidden : .visible, for: .navigationBar)
        // Not from under Text Settings, whose popover hangs from a button in the bar.
        .onChange(of: twoPages, initial: true) { _, twoPages in barHidden = twoPages && !showingTextSettings }
        // The widget opened another highlight in the article already showing.
        .onChange(of: highlightID) { _, id in
            guard let id, restoredPosition else { return }
            Task { _ = await controller.jumpToHighlight(id) }
        }
        .preference(key: PagesFillWindowKey.self, value: pagesFillWindow)
        .background(BackSwipeDisabler())
        // Highlights: a side column where there is room (iPad, iPhone Duo
        // open). On a compact screen the inspector would become a sheet with
        // no bar of its own, its title landing in the reader's bar, so there
        // it is a plain sheet with a title and Done, half height by default.
        .inspector(isPresented: presented($showingHighlights, inSizeClass: .regular)) {
            // Built only while shown, so its title and toolbar never leak into
            // the reader's bar (the inspector keeps its content around even
            // when it is closed, or when the sheet is the one showing).
            if presented($showingHighlights, inSizeClass: .regular).wrappedValue {
                NavigationStack { highlightsPanel }
                    .inspectorColumnWidth(min: 280, ideal: 340, max: 420)
            }
        }
        .sheet(isPresented: presented($showingHighlights, inSizeClass: .compact)) {
            NavigationStack {
                highlightsPanel
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingHighlights = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        // Text Settings on a compact screen: a half-height sheet that leaves
        // the article visible so changes show as they're made. (The popover
        // version is on the toolbar button; letting it adapt to a sheet gave
        // a content-sized sliver in landscape.)
        .sheet(isPresented: presented($showingTextSettings, inSizeClass: .compact)) {
            TextSettingsView(settings: settings)
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        .sheet(item: $editingNote) { target in
            NoteEditorView(highlight: target.highlight)
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $sheet) { sheet in
            ArticleSheetView(sheet: sheet)
        }
        .sheet(isPresented: $showingKeyPoints, onDismiss: {
            if askAfterKeyPoints {
                askAfterKeyPoints = false
                showingAsk = true
            }
        }) {
            if let article, let articleText {
                KeyPointsView(
                    articleID: article.id,
                    title: article.title,
                    text: articleText,
                    contentVersion: article.downloadedContentVersion ?? article.contentVersion ?? ""
                ) {
                    askAfterKeyPoints = true
                    showingKeyPoints = false
                }
                .presentationDetents([.medium, .large])
            }
        }
        .sheet(isPresented: $showingSelectionIntro) {
            SelectionIntroView { keepOldWay in
                highlightOnLift = keepOldWay
                showingSelectionIntro = false
            }
            // Seen once it is on screen: a reader closed before it showed asks again next time.
            .onAppear { selectionIntroSeen = true }
        }
        .sheet(isPresented: $showingAsk) {
            if let article {
                AskArticleView(articleID: article.id, title: article.title)
                    .presentationDetents([.medium, .large])
            }
        }
        .sheet(item: $translating) { request in
            TranslatedArticleView(title: request.title, text: request.text, source: request.language)
        }
        .appEntityIdentifier(EntityIdentifier(for: ArticleEntity.self, identifier: articleID))
        .sheet(item: $lookingUp) { term in
            LookUpView(term: term.id).ignoresSafeArea()
        }
        .task(id: articleID) {
            await loadContent()
        }
        .onChange(of: article?.contentVersion) { old, _ in
            // A sync replaced the text while reading; show the new copy.
            if old != nil { Task { await loadContent() } }
        }
        .onChange(of: article, initial: true) { _, article in
            if let article {
                shownID = article.persistentModelID
                shownURL = article.url
            } else if let replacement {
                onReplaced(replacement.id)
            }
        }
        .onChange(of: article?.status) { _, _ in
            // The server finished extracting it.
            if pageHTML == nil { Task { await loadContent() } }
        }
        .onChange(of: paintSignature) { _, _ in
            Task { await repaint() }
        }
        .onChange(of: settings.theme) { _, _ in pushSettings() }
        .onChange(of: settings.fontID) { _, _ in pushSettings() }
        .onChange(of: settings.fontSize) { _, _ in pushSettings() }
        .onChange(of: settings.lineHeight) { _, _ in pushSettings() }
        .onChange(of: settings.width) { _, _ in pushSettings() }
        .onChange(of: settings.justify) { _, _ in pushSettings() }
        .onChange(of: colorScheme) { _, _ in pushSettings() }
        .onChange(of: highlightColor, initial: true) { _, _ in applySelectionStyle() }
        .onChange(of: highlightOnLift, initial: true) { _, _ in applySelectionStyle() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { controller.flushProgress() }
        }
        .onAppear(perform: wireController)
        .onDisappear {
            commitSelection()
            controller.flushProgress()
        }
    }

    @ViewBuilder
    private func content(for article: Article) -> some View {
        if let pageHTML {
            GeometryReader { geometry in
                ReaderWebView(
                    html: pageHTML,
                    baseURL: ReaderPage.baseURL(articleID: article.id),
                    storage: model.storage,
                    controller: controller,
                    backgroundColor: UIColor(theme.background),
                    insets: twoPages ? EdgeInsets() : geometry.safeAreaInsets,
                    twoPages: twoPages,
                    pageTurns: settings.pageTurns && !reduceMotion
                )
                // Text scrolls under the top and bottom bars; the sides stay
                // clear so a vertical rail (iPhone Duo) or a notch never covers it.
                // Two pages reach every edge and keep their own margins.
                .ignoresSafeArea(edges: twoPages ? .all : .vertical)
                .overlay {
                    if twoPages, !pagesFillWindow { barBacking(insets: geometry.safeAreaInsets) }
                }
                .overlay(alignment: .topLeading) {
                    highlightToolbar(insets: insetsAbovePlayer(geometry.safeAreaInsets))
                }
                .animation(.easeOut(duration: 0.15), value: toolbarAnchor != nil)
            }
        } else if let loadError {
            ContentUnavailableView {
                Label("Not available offline", systemImage: "wifi.slash")
            } description: {
                Text(loadError)
            } actions: {
                Button("Try Again") { Task { await loadContent() } }
                if let url = URL(string: article.url) {
                    Button("Open Original") { UIApplication.shared.open(url) }
                }
            }
        } else if article.isPending {
            PendingArticleView(article: article)
        } else if article.isFailed {
            ContentUnavailableView {
                Label(article.failureReason ?? "Couldn't save this page", systemImage: "exclamationmark.triangle")
            } description: {
                Text("Texthyper couldn't save the text of this page.")
            } actions: {
                if let url = URL(string: article.url) {
                    Button("Open Original") { UIApplication.shared.open(url) }
                }
            }
        } else {
            ProgressView()
        }
    }

    /// The bars come over the two pages rather than move them. Under each bar
    /// the paper is blank for as long as it shows, so its buttons are not
    /// read against the text.
    private func barBacking(insets: EdgeInsets) -> some View {
        let paper = theme.background
        let fade = 20.0
        func edge(_ inset: CGFloat, from start: UnitPoint, to end: UnitPoint, vertical: Bool) -> some View {
            LinearGradient(stops: [.init(color: paper, location: inset / (inset + fade)), .init(color: paper.opacity(0), location: 1)], startPoint: start, endPoint: end)
                .frame(width: vertical ? nil : inset + fade, height: vertical ? inset + fade : nil)
                .opacity(inset > 0 ? 1 : 0)
        }
        return ZStack {
            edge(insets.top, from: .top, to: .bottom, vertical: true).frame(maxHeight: .infinity, alignment: .top)
            edge(insets.leading, from: .leading, to: .trailing, vertical: false).frame(maxWidth: .infinity, alignment: .leading)
            edge(insets.trailing, from: .trailing, to: .leading, vertical: false).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .transition(.opacity)
    }

    /// The player floats over the reader, at the bottom, while an article is read aloud.
    private func insetsAbovePlayer(_ insets: EdgeInsets) -> EdgeInsets {
        var insets = insets
        if model.speaker.item != nil { insets.bottom += 64 }
        return insets
    }

    @ViewBuilder
    private func highlightToolbar(insets: EdgeInsets) -> some View {
        if let anchor = toolbarAnchor {
            if let highlight = focusedHighlight, highlights.contains(where: { $0 === highlight }), let article {
                HighlightToolbar(quote: highlight.quoteExact, color: highlight.color, comment: highlight.comment, shareCard: HighlightCard(highlight, article: article), articleURL: article.url, anchor: anchor, insets: insets) { color in
                    highlightColor = color
                    model.setColor(highlight, color)
                } onNote: {
                    unfocus()
                    editingNote = NoteTarget(highlight: highlight)
                } onLookUp: {
                    lookingUp = LookUpTerm(id: highlight.quoteExact)
                } onDelete: {
                    unfocus()
                    model.delete(highlight)
                }
            }
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if let article {
            let placement: ToolbarItemPlacement = sizeClass == .compact ? .bottomBar : .topBarTrailing
            ToolbarItemGroup(placement: placement) {
                Button {
                    model.toggleLike(article)
                } label: {
                    Label(article.liked ? "Unlike" : "Like", systemImage: article.liked ? "heart.fill" : "heart")
                }
                if sizeClass == .compact { Spacer() }
                Button {
                    if article.archived {
                        model.setArchived(article, false)
                    } else {
                        model.setArchived(article, true)
                        onArchived()
                    }
                } label: {
                    Label(article.archived ? "Unarchive" : "Archive", systemImage: article.archived ? "tray.and.arrow.up" : "archivebox")
                }
                if sizeClass == .compact { Spacer() }
                if listenOn || model.speaker.isReading(article.id) {
                    listenButton(for: article)
                    if sizeClass == .compact { Spacer() }
                }
                Button {
                    showingTextSettings = true
                } label: {
                    Label("Text Settings", systemImage: "textformat.size")
                }
                // A popover from the button where there is room (iPad, iPhone
                // Duo open); the compact-screen sheet is on the reader body.
                .popover(isPresented: presented($showingTextSettings, inSizeClass: .regular)) {
                    TextSettingsView(settings: settings)
                        .frame(minWidth: 360, minHeight: 560)
                }
                if sizeClass == .compact { Spacer() }
                Button {
                    showingHighlights.toggle()
                } label: {
                    // A Label with one image: a custom view is left out of the
                    // iPhone Duo's vertical bar, and an overlay isn't drawn.
                    Label {
                        Text("Highlights")
                    } icon: {
                        Image(uiImage: HighlightsIcon.image(count: highlights.count, dark: theme.isDark))
                    }
                }
                .accessibilityValue(highlights.isEmpty ? "" : "\(highlights.count)")
                if sizeClass == .compact { Spacer() }
                Menu {
                    Button {
                        showingHighlights.toggle()
                    } label: {
                        Label("^[\(highlights.count) Highlight](inflect: true)", systemImage: "highlighter")
                    }
                    intelligenceItems(for: article)
                    Divider()
                    ArticleMenu(article: article, sheet: $sheet)
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
            }
        }
    }

    private func listenButton(for article: Article) -> some View {
        let reading = model.speaker.isReading(article.id) && model.speaker.isPlaying
        return Button {
            if model.speaker.isReading(article.id) {
                model.speaker.togglePlayback()
            } else {
                Task { try? await model.listen(to: article) }
            }
        } label: {
            Label(reading ? "Pause" : "Listen", systemImage: reading ? "pause.fill" : "headphones")
        }
        .disabled(pageHTML == nil)
    }

    @ViewBuilder
    private func intelligenceItems(for article: Article) -> some View {
        if pageHTML != nil {
            if ArticleAssistant.isAvailable {
                if !keyPointsOn, let articleText, articleText.wordCount > 150 {
                    Button {
                        showingKeyPoints = true
                    } label: {
                        Label("Key Points", systemImage: "list.bullet")
                    }
                }
                Button {
                    showingAsk = true
                } label: {
                    Label("Ask AI", systemImage: "sparkles")
                }
            }
            if let foreignLanguage, let text = articleText {
                Button {
                    translating = Translating(title: article.title, text: text, language: foreignLanguage)
                } label: {
                    Label("Translate", systemImage: "translate")
                }
            }
        }
    }

    // MARK: Loading

    private func loadContent() async {
        guard let article else { return }
        loadError = nil
        if let html = model.storage.content(articleID: article.id), !article.needsContentDownload || !isOnlineLikely {
            showPage(article, contentHTML: html)
            return
        }
        guard article.isReady else { return }
        do {
            try await model.downloadContent(articleID: article.id)
            if let html = model.storage.content(articleID: article.id) {
                showPage(article, contentHTML: html)
            } else {
                loadError = "The server has no text for this article yet."
            }
        } catch {
            if let html = model.storage.content(articleID: article.id) {
                showPage(article, contentHTML: html)
            } else {
                loadError = error.localizedDescription
            }
        }
    }

    private func showPage(_ article: Article, contentHTML: String) {
        var page = settings.pageSettings(colorScheme: colorScheme)
        page["spread"] = twoPages
        let text = ArticleText(html: contentHTML)
        let version = article.downloadedContentVersion ?? article.contentVersion ?? ""
        var keyPoints = ReaderPage.KeyPointsBlock.none
        if keyPointsOn, ArticleAssistant.isAvailable, text.wordCount > 150 {
            if let cached = model.storage.keyPoints(articleID: article.id, contentVersion: version) {
                keyPoints = .ready(cached)
            } else {
                keyPoints = .pending
                Task { await makeKeyPoints(text: text, title: article.title, articleID: article.id, version: version) }
            }
        }
        articleText = text
        foreignLanguage = TranslatedArticleView.foreignLanguage(of: text)
        pageHTML = ReaderPage.html(for: article, contentHTML: contentHTML, storage: model.storage, settings: page, keyPoints: keyPoints)
    }

    /// Made once per version of the text and kept with the offline copy.
    private func makeKeyPoints(text: ArticleText, title: String, articleID: String, version: String) async {
        let points = try? await ArticleAssistant.keyPoints(for: text, title: title, contentVersion: version)
        if let points { try? model.storage.writeKeyPoints(points, articleID: articleID) }
        for _ in 0 ..< 50 where !controller.isReady {
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard articleID == self.articleID else { return }
        await controller.setKeyPoints(points.map(ReaderPage.keyPointsInner))
    }

    /// Prefer the offline copy when it's current; only refetch stale copies.
    private var isOnlineLikely: Bool { true }

    private func wireController() {
        controller.onReady = {
            // A new page (first load or new text): nothing is painted yet.
            paintedSignature = nil
            paintedIDs = []
            Task {
                await repaint()
                await restorePosition()
            }
        }
        controller.onProgress = { fraction, position in
            guard restoredPosition, let article else { return }
            model.saveProgress(article, fraction: fraction, position: position)
        }
        controller.onOpenLink = { url in
            if url == ReaderPage.askURL {
                showingAsk = true
            } else {
                // Not the openURL environment value: on iOS 26 it changes each
                // time the reader is drawn, and reading it here drew the
                // reader again, forever.
                UIApplication.shared.open(url)
            }
        }
        controller.onHighlightTapped = { id, rect in
            guard let highlight = highlights.first(where: { $0.id == id }) else { return }
            controller.setActive(id)
            focusedHighlight = highlight
            toolbarAnchor = rect
        }
        controller.onTouchDown = {
            touchedAt = .now
        }
        controller.onTouchesEnded = { held in
            Task {
                // The long press only reports its selection after the lift.
                try? await Task.sleep(for: .milliseconds(150))
                await followSelection(held: held)
            }
        }
        controller.onSlideEnded = {
            Task {
                guard let passage = await controller.endSlide() else { return }
                if focusedHighlight != nil { unfocus() }
                store(passage)
                await repaint()
                controller.remove(id: ReaderController.slideID)
            }
        }
        controller.onParagraphDoubleTapped = { paragraph in
            Task { await highlightParagraph(paragraph) }
        }
        controller.onSelectionAction = { action in
            Task { await highlightSelection(action) }
        }
        controller.onSelectionCleared = {
            selectionEndedAt = .now
            commitSelection()
        }
        controller.onScrollStart = {
            isScrolling = true
            toolbarAnchor = nil
            if focusedHighlight != nil { unfocus() }
        }
        controller.onScrollEnd = {
            isScrolling = false
            Task { await followSelection() }
        }
        controller.onScrollDirection = { down in
            guard restoredPosition else { return }
            withAnimation { barHidden = down }
        }
        controller.onTap = {
            // The second tap of a double tap, which opened a toolbar of its own.
            if Date.now.timeIntervalSince(controller.doubleTappedAt) < 0.6 { return }
            if focusedHighlight != nil {
                unfocus()
            } else if isPlainTap(at: .now) {
                // Wait out a double tap, which selects a word instead.
                let tappedAt = Date.now
                Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    guard touchedAt <= tappedAt, isPlainTap(at: tappedAt) else { return }
                    withAnimation { barHidden.toggle() }
                }
            }
        }
    }

    private func applySelectionStyle() {
        controller.highlightsOnLift = highlightOnLift
        let tint = highlightOnLift ? UIColor(HighlightColor(highlightColor).tint) : nil
        controller.setHighlightColor(highlightColor, tint: tint)
    }

    /// Someone who has highlighted before learns, once, that a selection no
    /// longer becomes a highlight on its own, and may keep the old way.
    /// Nobody else has anything to unlearn.
    private func introduceSelectionMenu() {
        guard !selectionIntroSeen else { return }
        let highlighted = ((try? context.fetchCount(FetchDescriptor<Highlight>())) ?? 0) > 0
        if highlighted, !highlightOnLift {
            showingSelectionIntro = true
        } else {
            selectionIntroSeen = true
        }
    }

    private func restorePosition() async {
        guard let article else { return }
        if let highlightID, await controller.jumpToHighlight(highlightID) {
            // opened at the highlight
        } else if let position = article.progressPosition, position > 0, await controller.scrollToPosition(position) {
            // scrolled to the exact passage
        } else if article.progressFraction > 0.01, article.progressFraction < 0.99 {
            controller.scrollToFraction(article.progressFraction)
        }
        controller.showPages()
        try? await Task.sleep(for: .milliseconds(300))
        restoredPosition = true
        introduceSelectionMenu()
    }

    private func pushSettings() {
        controller.applySettings(settings.pageSettings(colorScheme: colorScheme))
    }

    // MARK: Highlights

    /// Everything about the highlights that shows in the page.
    private var paintSignature: [String] {
        highlights.map { "\($0.id):\($0.comment ?? ""):\($0.color)" }
    }

    /// Repaints every highlight (re-anchoring each one walks the article), so
    /// it only runs when what's painted would change: creating a highlight
    /// used to repaint three times.
    private func repaint() async {
        guard controller.isReady else { return }
        let signature = paintSignature
        guard signature != paintedSignature else { return }
        paintedSignature = signature
        let current = Set(highlights.map(\.id))
        for id in paintedIDs.subtracting(current) {
            controller.remove(id: id)
        }
        paintResults = await controller.paintAll(highlights.map(\.dto))
        paintedIDs = current
    }

    /// With highlighting on lift, takes the selection for the highlight it
    /// becomes, once it has settled. A single word picked up by a quick touch
    /// (a double tap) is taken for an accident and let go; a long press on a
    /// word, or any touch that leaves more than one word selected, is meant.
    private func followSelection(held: TimeInterval? = nil) async {
        guard controller.hasSelection, !isScrolling, let selection = await controller.currentSelection() else { return }
        guard controller.hasSelection, !isScrolling else { return }
        if Date.now.timeIntervalSince(controller.doubleTappedAt) < 1 {
            controller.clearSelection()
            return
        }
        if highlightOnLift, pendingSelection == nil, let held, held < 0.35, !selection.quote.exact.contains(" ") {
            ignoreTapsUntil = .now.addingTimeInterval(1)
            controller.clearSelection()
            return
        }
        if focusedHighlight != nil { unfocus() }
        guard highlightOnLift else { return }
        pendingSelection = selection
    }

    /// The whole paragraph, in the colour last picked, with its toolbar open
    /// so Delete is one tap away. One already there just shows its toolbar.
    private func highlightParagraph(_ paragraph: ReaderController.Selection) async {
        // Two quick taps to stop a fling are not a request.
        guard !isScrolling else { return }
        ignoreTapsUntil = .now.addingTimeInterval(0.5)
        pendingSelection = nil
        await controller.endSelection()
        guard let highlight = store(paragraph) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        await repaint()
        controller.setActive(highlight.id)
        focusedHighlight = highlight
        toolbarAnchor = await controller.highlightRect(highlight.id)
    }

    /// Highlight or Note from the selection's menu.
    private func highlightSelection(_ action: SelectionAction) async {
        guard let selection = await controller.currentSelection() else { return }
        await controller.endSelection()
        guard let highlight = store(selection) else { return }
        if action == .note {
            editingNote = NoteTarget(highlight: highlight)
        }
    }

    /// Stores the selected passage as a highlight when the selection ends.
    private func commitSelection() {
        guard let selection = pendingSelection else { return }
        pendingSelection = nil
        store(selection)
    }

    /// A new highlight over a passage, in the colour last picked.
    @discardableResult
    private func store(_ selection: ReaderController.Selection) -> Highlight? {
        guard let article else { return nil }
        if let existing = highlights.first(where: { $0.positionStart == selection.position.start && $0.positionEnd == selection.position.end }) {
            return existing
        }
        let input = HighlightInput(
            quote: selection.quote,
            position: selection.position,
            contentVersion: article.downloadedContentVersion ?? article.contentVersion ?? "",
            color: highlightColor
        )
        return model.createHighlight(articleID: article.id, input)
    }

    /// A tap that neither ended a selection nor started one. (The page
    /// reports the tap and the selection going away in either order.)
    private func isPlainTap(at time: Date) -> Bool {
        pendingSelection == nil && !controller.hasSelection && abs(time.timeIntervalSince(selectionEndedAt)) > 0.5
            && Date.now > ignoreTapsUntil
    }

    private func unfocus() {
        focusedHighlight = nil
        toolbarAnchor = nil
        controller.setActive(nil)
    }
}

/// Whether a reader's two pages have the whole window, for the split view to
/// take the status bar out of their way too.
struct PagesFillWindowKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

private struct NoteTarget: Identifiable {
    let id = UUID()
    let highlight: Highlight
}

private struct Translating: Identifiable {
    let id = UUID()
    let title: String
    let text: ArticleText
    let language: Locale.Language
}

private struct LookUpTerm: Identifiable {
    let id: String
}
