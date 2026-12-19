import Observation
import SwiftUI
import TexthyperKit
import WebKit

/// Native side of the bridge in `ReaderPage.bridgeJS`.
@MainActor
@Observable
final class ReaderController {
    struct PaintResult: Equatable {
        var orphaned: Bool
        var method: String?
    }

    private(set) weak var webView: WKWebView?
    private(set) var isReady = false
    private(set) var hasSelection = false
    @ObservationIgnored private var selectionTint: UIColor?
    /// The colour a slide paints in.
    @ObservationIgnored private var highlightColor = "yellow"

    var onReady: (() -> Void)?
    /// The reading position, once scrolling pauses (or `flushProgress`).
    /// Saving it is a store write that refreshes every list showing the
    /// article, so it doesn't follow every scroll event.
    var onProgress: ((Double, Int?) -> Void)?
    @ObservationIgnored private var pendingProgress: (fraction: Double, position: Int?)?
    @ObservationIgnored private var progressTask: Task<Void, Never>?
    var onOpenLink: ((URL) -> Void)?
    var onHighlightTapped: ((String, CGRect) -> Void)?
    /// A tap on the text that hit neither a link nor a highlight.
    var onTap: (() -> Void)?
    /// A double tap on a paragraph, with the whole paragraph.
    var onParagraphDoubleTapped: ((Selection) -> Void)?
    /// When the last double tap landed. WebKit selects a word with the same
    /// double tap, which the reader lets go.
    @ObservationIgnored private(set) var doubleTappedAt = Date.distantPast
    /// A finger came down on the page, or the last one lifted. Selecting text
    /// (the long press, dragging a handle) ends with a lift, which is when
    /// the selection is what the reader meant.
    var onTouchDown: (() -> Void)?
    var onTouchesEnded: ((_ held: TimeInterval) -> Void)?
    /// The selection in the article went away (a tap elsewhere, a reload).
    var onSelectionCleared: (() -> Void)?
    /// A slide along the text ended; `endSlide()` has the passage.
    var onSlideEnded: (() -> Void)?
    /// Highlight or Note picked in the selection's menu.
    var onSelectionAction: ((SelectionAction) -> Void)?
    /// The old way: a selection is a highlight as soon as the finger lifts,
    /// and has no menu (`ReaderSettings.highlightOnLiftKey`).
    @ObservationIgnored var highlightsOnLift = false
    /// Whether a slide may start under the finger that just came down; nil
    /// until the page has answered.
    private(set) var slidable: Bool?
    /// The finger came down on a block that scrolls sideways itself (code, a
    /// table): a swipe there is not a page turn.
    private(set) var onSidewaysScroller = false
    var onScrollStart: (() -> Void)?
    var onScrollEnd: (() -> Void)?
    var onScrollDirection: ((_ down: Bool) -> Void)?

    /// Where the two pages sit in the web view, and how far the bars reach
    /// in over it; nil for the one scrolling column.
    struct Spread: Equatable {
        var left: CGFloat
        var width: CGFloat
        var top: CGFloat
        var bottom: CGFloat
    }

    var spread: Spread? {
        didSet {
            if spread != oldValue {
                pushLayout()
            }
        }
    }

    /// The pair of pages showing and how many there are, as the page last said.
    private(set) var page = 0
    private(set) var pages = 1
    /// The page asks for a turn (a tap on a page's edge, an arrow key, a
    /// trackpad swipe); the web view's coordinator turns it.
    @ObservationIgnored var onTurn: ((Int) -> Void)?
    /// The pages look different than a moment ago (laid out again, a
    /// highlight painted or removed) without a page having turned.
    @ObservationIgnored var onPagesChanged: (() -> Void)?

    struct Selection {
        var quote: QuoteSelector
        var position: PositionSelector
        var rect: CGRect
    }

    func attach(_ webView: WKWebView) {
        self.webView = webView
        webView.tintColor = selectionTint
    }

    // MARK: Messages from the page

    func receive(_ body: [String: Any]) {
        switch body["type"] as? String {
        case "ready":
            isReady = true
            pushLayout()
            onReady?()
        case "page":
            let shown = body["page"] as? Int ?? 0
            let moved = shown != page
            page = shown
            pages = body["pages"] as? Int ?? 1
            // Not a turn (`turnPage` already has the number): a jump to a highlight.
            if moved {
                onPagesChanged?()
            }
        case "turn":
            if let delta = body["delta"] as? Int {
                onTurn?(delta)
            }
        case "laidOut":
            onPagesChanged?()
        case "progress":
            pendingProgress = (body["fraction"] as? Double ?? 0, body["position"] as? Int)
            progressTask?.cancel()
            progressTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled else { return }
                self?.flushProgress()
            }
        case "openLink":
            if let s = body["url"] as? String, let url = URL(string: s) {
                onOpenLink?(url)
            }
        case "highlightTapped":
            if let id = body["id"] as? String {
                onHighlightTapped?(id, Self.rect(from: body["rect"]))
            }
        case "selectionChanged":
            let had = hasSelection
            hasSelection = body["hasSelection"] as? Bool ?? false
            if had, !hasSelection {
                onSelectionCleared?()
                onPagesChanged?()
            }
        case "tap":
            onTap?()
        case "touchStart":
            slidable = body["slidable"] as? Bool ?? false
            onSidewaysScroller = body["sideways"] as? Bool ?? false
        case "scrollStart":
            onScrollStart?()
        case "scrollEnd":
            onScrollEnd?()
        case "scrollDirection":
            onScrollDirection?(body["direction"] as? String == "down")
        default:
            break
        }
    }

    func flushProgress() {
        progressTask?.cancel()
        progressTask = nil
        guard let progress = pendingProgress else { return }
        pendingProgress = nil
        onProgress?(progress.fraction, progress.position)
    }

    private static func rect(from value: Any?) -> CGRect {
        guard let r = value as? [String: Any] else { return .zero }
        return CGRect(
            x: r["left"] as? Double ?? 0, y: r["top"] as? Double ?? 0,
            width: r["width"] as? Double ?? 0, height: r["height"] as? Double ?? 0
        )
    }

    // MARK: Calls into the page

    @discardableResult
    private func call(_ script: String) async -> Any? {
        guard let webView, isReady else { return nil }
        return try? await webView.evaluateJavaScript("(() => { try { return \(script); } catch (e) { return { error: String(e) }; } })()")
    }

    func applySettings(_ settings: [String: Any]) {
        Task { _ = await call("window.texthyper.applySettings(\(Self.json(settings)))") }
    }

    private func pushLayout() {
        let layout: Any = spread.map { ["left": $0.left, "width": $0.width, "top": $0.top, "bottom": $0.bottom] } ?? NSNull()
        Task { _ = await call("window.texthyper.setLayout(\(Self.json(layout)))") }
    }

    func canTurn(_ delta: Int) -> Bool {
        spread != nil && (0 ..< pages).contains(page + delta)
    }

    /// Shows the next or previous pair of pages; false at either end.
    @discardableResult
    func turnPage(_ delta: Int, animated: Bool) async -> Bool {
        guard let shown = await call("window.texthyper.turnPage(\(delta), \(animated))") as? Int else { return false }
        page = shown
        return true
    }

    /// Shows another pair of pages for a picture of it, without going there;
    /// nil goes back to the pair the reader is on.
    func peek(_ page: Int?) async {
        await call("window.texthyper.peek(\(page.map(String.init) ?? "null"))")
    }

    /// Returns once the page has finished its last turn and noted the
    /// reading position (or after a second, whichever is first).
    func settled() async {
        for _ in 0 ..< 20 {
            if await call("window.texthyper.settled()") as? Bool != false {
                return
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// Returns once the page has drawn what it was last told to show, so a
    /// picture of the web view taken next has it.
    func drawn() async {
        _ = try? await webView?.callAsyncJavaScript(
            "await new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)))", contentWorld: .page
        )
    }

    /// Two pages stay hidden until they are the right ones (the reading
    /// position is back).
    func showPages() {
        Task { _ = await call("window.texthyper.show()") }
    }

    func setTopInset(_ inset: CGFloat) {
        Task { _ = await call("window.texthyper.setTopInset(\(inset))") }
    }

    func paintAll(_ highlights: [HighlightDTO]) async -> [String: PaintResult] {
        guard let data = try? APIJSON.encoder.encode(highlights) else { return [:] }
        let json = String(decoding: data, as: UTF8.self)
        guard let raw = await call("window.texthyper.paintAll(\(json))") as? [String: Any] else { return [:] }
        onPagesChanged?()
        return raw.mapValues { value in
            let r = value as? [String: Any] ?? [:]
            return PaintResult(orphaned: r["orphaned"] as? Bool ?? false, method: r["method"] as? String)
        }
    }

    func remove(id: String) {
        Task {
            await call("window.texthyper.remove(\(Self.json(id)))")
            onPagesChanged?()
        }
    }

    /// A double tap landed where the last finger came down: a highlight
    /// shows its toolbar, a paragraph becomes one.
    func doubleTapped() {
        doubleTappedAt = .now
        Task {
            guard let raw = await call("window.texthyper.doubleTapTarget()") as? [String: Any] else {
                // Nothing to highlight (a heading, code, a link): the word WebKit selected stays.
                doubleTappedAt = .distantPast
                return
            }
            if let id = raw["highlight"] as? String {
                onHighlightTapped?(id, Self.rect(from: raw["rect"]))
            } else if let paragraph = Self.selection(from: raw) {
                onParagraphDoubleTapped?(paragraph)
            }
        }
    }

    func currentSelection() async -> Selection? {
        Self.selection(from: await call("window.texthyper.currentSelection()"))
    }

    // MARK: Sliding

    func touchBegan() {
        slidable = nil
    }

    func slide(from start: CGPoint, to point: CGPoint) {
        Task { _ = await call("window.texthyper.slideTo(\(start.x), \(start.y), \(point.x), \(point.y), \(Self.json(highlightColor)))") }
    }

    func endSlide() async -> Selection? {
        Self.selection(from: await call("window.texthyper.endSlide()"))
    }

    func cancelSlide() {
        Task { _ = await call("window.texthyper.cancelSlide()") }
    }

    static let slideID = "th-slide"

    private static func selection(from value: Any?) -> Selection? {
        guard let raw = value as? [String: Any],
              let quote = raw["quote"] as? [String: Any],
              let position = raw["position"] as? [String: Any],
              let exact = quote["exact"] as? String,
              let start = position["start"] as? Int,
              let end = position["end"] as? Int
        else {
            return nil
        }
        return Selection(
            quote: QuoteSelector(exact: exact, prefix: quote["prefix"] as? String ?? "", suffix: quote["suffix"] as? String ?? ""),
            position: PositionSelector(start: start, end: end),
            rect: Self.rect(from: raw["rect"])
        )
    }

    func clearSelection() {
        Task { await endSelection() }
    }

    /// Clears the selection and returns once the page has let go of it, so a
    /// text field shown next can take the keyboard.
    func endSelection() async {
        await call("window.texthyper.clearSelection()")
        webView?.endEditing(true)
    }

    /// When the selection becomes a highlight on lift, it is drawn in the
    /// highlight's colour, so it already looks like what it becomes; nil
    /// leaves the usual selection colour.
    func setHighlightColor(_ name: String, tint: UIColor?) {
        highlightColor = name
        selectionTint = tint
        webView?.tintColor = tint
    }

    func setActive(_ id: String?) {
        Task {
            await call("window.texthyper.setActive(\(id.map(Self.json) ?? "null"))")
            onPagesChanged?()
        }
    }

    func highlightRect(_ id: String) async -> CGRect? {
        let value = await call("window.texthyper.highlightRect(\(Self.json(id)))")
        return value == nil || value is NSNull ? nil : Self.rect(from: value)
    }

    func scrollToHighlight(_ id: String) {
        Task { _ = await call("window.texthyper.scrollToHighlight(\(Self.json(id)))") }
    }

    /// Opening an article at a highlight: no animation, and false when the
    /// highlight isn't on the page.
    func jumpToHighlight(_ id: String) async -> Bool {
        await call("window.texthyper.scrollToHighlight(\(Self.json(id)), true)") as? Bool ?? false
    }

    func scrollToPosition(_ position: Int) async -> Bool {
        await call("window.texthyper.scrollToPosition(\(position))") as? Bool ?? false
    }

    func scrollToFraction(_ fraction: Double) {
        Task { _ = await call("window.texthyper.scrollToFraction(\(fraction))") }
    }

    /// Fills the key points block, or takes it away with nil.
    func setKeyPoints(_ html: String?) async {
        await call("window.texthyper.setKeyPoints(\(html.map(Self.json) ?? "null"))")
    }

    private static func json(_ value: Any) -> String {
        if let string = value as? String {
            return ReaderPage.jsonString(string)
        }
        guard JSONSerialization.isValidJSONObject(value) else { return "null" }
        return (try? JSONSerialization.data(withJSONObject: value)).map { String(decoding: $0, as: UTF8.self) } ?? "null"
    }
}

enum SelectionAction {
    case highlight, note
}

/// A selection in the article gets Highlight and Note ahead of the system's
/// Copy, Look Up, Translate and Share. With highlighting on lift it has no
/// menu at all: the selection is the highlight. Elsewhere (the title) it is
/// the usual menu.
final class HighlightingWebView: WKWebView {
    /// Whether the selection is inside the article body.
    var canHighlight: () -> Bool = { true }
    var highlightsOnLift: () -> Bool = { false }
    var onSelectionAction: (SelectionAction) -> Void = { _ in }
    /// The view was laid out or moved to a window: where the two pages go may have changed.
    var onLayout: () -> Void = {}

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        onLayout()
    }

    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard canHighlight() else { return }
        if highlightsOnLift() {
            builder.replaceChildren(ofMenu: .root) { _ in [] }
            return
        }
        let actions = UIMenu(options: .displayInline, children: [
            UIAction(title: String(localized: "Highlight")) { [weak self] _ in self?.onSelectionAction(.highlight) },
            UIAction(title: String(localized: "Note")) { [weak self] _ in self?.onSelectionAction(.note) },
        ])
        builder.insertChild(actions, atStartOfMenu: .root)
    }
}

/// Watches fingers come down on and lift off the page without ever
/// recognizing, so WebKit's own gestures (scrolling, selecting, dragging a
/// selection handle) are untouched.
final class TouchTracker: UIGestureRecognizer, UIGestureRecognizerDelegate {
    var onDown: (() -> Void)?
    /// A lone finger moved, with where it came down and where it is now.
    var onMove: ((_ from: CGPoint, _ to: CGPoint) -> Void)?
    /// A second finger came down: whatever one finger was doing is over.
    var onMoreFingers: (() -> Void)?
    /// With how long the touch lasted, from the first finger down.
    var onAllUp: ((TimeInterval) -> Void)?
    /// Two quick taps close together. Counted here rather than with a tap
    /// recognizer, which WebKit's own double tap (selecting a word) keeps
    /// from ever firing, and so that single taps never wait for a second.
    var onDoubleTap: (() -> Void)?
    private var active = 0
    private var began = Date.now
    private var start = CGPoint.zero
    private var moved = false
    private var fingers = 0
    private var lastTap: (at: Date, point: CGPoint)?

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with _: UIEvent) {
        if active == 0 {
            began = .now
            start = touches.first.map { $0.location(in: view) } ?? .zero
            moved = false
            fingers = 0
            onDown?()
        }
        active += touches.count
        fingers += touches.count
        if active > 1 {
            onMoreFingers?()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard active == 1, event.allTouches?.count == 1, let touch = touches.first else { return }
        let point = touch.location(in: view)
        if hypot(point.x - start.x, point.y - start.y) > 10 { moved = true }
        onMove?(start, point)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with _: UIEvent) {
        lifted(touches.count)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with _: UIEvent) {
        lifted(touches.count)
    }

    override func reset() {
        active = 0
    }

    private func lifted(_ count: Int) {
        active = max(0, active - count)
        guard active == 0 else { return }
        state = .failed
        let held = Date.now.timeIntervalSince(began)
        onAllUp?(held)
        countTap(held: held)
    }

    private func countTap(held: TimeInterval) {
        guard fingers == 1, !moved, held < 0.3 else {
            lastTap = nil
            return
        }
        if let last = lastTap, began.timeIntervalSince(last.at) < 0.35, hypot(start.x - last.point.x, start.y - last.point.y) < 30 {
            lastTap = nil
            onDoubleTap?()
        } else {
            lastTap = (.now, start)
        }
    }

    func gestureRecognizer(_: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer) -> Bool {
        true
    }
}

/// A finger put on the text and moved sideways: the passage it passes over
/// becomes a highlight, with no long press first. A drag that goes mostly up
/// or down fails at once and is the scroll it always was; one that starts at
/// the screen's edge is left to the back swipe. While text is selected, a
/// finger is dragging a handle or about to tap the selection away, so no
/// slide starts.
final class SlideRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    /// Whether the page says a slide may start here; nil while it hasn't answered.
    var canSlide: () -> Bool? = { nil }
    var hasSelection: () -> Bool = { false }
    private(set) var start = CGPoint.zero
    private var began = Date.now

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = true
        delaysTouchesBegan = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first, let view, event.allTouches?.count == 1 else {
            state = state == .possible ? .failed : .cancelled
            return
        }
        start = touch.location(in: view)
        began = .now
        if hasSelection() || start.x < 16 || start.x > view.bounds.width - 16 {
            state = .failed
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with _: UIEvent) {
        guard let touch = touches.first, let view else { return }
        guard state == .possible else {
            state = .changed
            return
        }
        let point = touch.location(in: view)
        let dx = abs(point.x - start.x), dy = abs(point.y - start.y)
        guard max(dx, dy) > 10 else { return }
        // Sideways, and soon after touching down: a finger that held still
        // first is starting a long press selection.
        guard dx > dy * 1.5, Date.now.timeIntervalSince(began) < 0.45 else {
            state = .failed
            return
        }
        switch canSlide() {
        case true: state = .began
        case false: state = .failed
        default: break
        }
    }

    override func touchesEnded(_: Set<UITouch>, with _: UIEvent) {
        state = state == .possible ? .failed : .ended
    }

    /// WebKit's touch-highlight recognizer fires on any finger that rests a
    /// moment before moving; it must not end the slide. A real long press
    /// (the selection with handles) is left alone by the time limit above.
    override func canBePrevented(by _: UIGestureRecognizer) -> Bool {
        false
    }

    override func touchesCancelled(_: Set<UITouch>, with _: UIEvent) {
        state = state == .possible ? .failed : .cancelled
    }

    /// Scrolling and the back swipe wait until this has made up its mind,
    /// which takes the first 10 points of movement.
    func gestureRecognizer(_: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        other is UIPanGestureRecognizer
    }
}

struct ReaderWebView: UIViewRepresentable {
    let html: String
    let baseURL: URL
    let storage: ArticleStorage
    let controller: ReaderController
    let backgroundColor: UIColor
    /// The bars' safe area, applied as content insets so text scrolls under them.
    let insets: EdgeInsets
    /// Two pages side by side instead of one scrolling column.
    var twoPages = false
    /// Whether a page turns over like paper.
    var pageTurns = true

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    /// The web view, with room over it for the paper of a turning page.
    final class Container: UIView {
        let webView: HighlightingWebView

        init(webView: HighlightingWebView) {
            self.webView = webView
            super.init(frame: .zero)
            webView.frame = bounds
            webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(webView)
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
    }

    func makeUIView(context: Context) -> Container {
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(ReaderSchemeHandler(storage: storage), forURLScheme: ReaderSchemeHandler.scheme)
        configuration.userContentController.add(context.coordinator, name: "texthyper")
        configuration.dataDetectorTypes = []
        configuration.allowsInlineMediaPlayback = true

        let webView = HighlightingWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        applyBackground(to: webView)
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.allowsLinkPreview = false
        webView.canHighlight = { [controller] in controller.hasSelection }
        webView.highlightsOnLift = { [controller] in controller.highlightsOnLift }
        webView.onSelectionAction = { [controller] action in controller.onSelectionAction?(action) }
        let touches = TouchTracker()
        touches.onDown = { [controller] in
            controller.touchBegan()
            controller.onTouchDown?()
        }
        let slide = SlideRecognizer()
        slide.canSlide = { [controller] in controller.slidable }
        slide.hasSelection = { [controller] in controller.hasSelection }
        slide.addTarget(context.coordinator, action: #selector(Coordinator.slid(_:)))
        webView.addGestureRecognizer(slide)
        let container = Container(webView: webView)
        context.coordinator.install(on: webView, in: container, slide: slide)
        touches.onMove = { [weak coordinator = context.coordinator] from, to in coordinator?.touchMoved(from: from, to: to) }
        touches.onDoubleTap = { [controller] in controller.doubleTapped() }
        touches.onMoreFingers = { [weak coordinator = context.coordinator] in coordinator?.touchesEnded() }
        touches.onAllUp = { [controller, weak coordinator = context.coordinator] held in
            coordinator?.touchesEnded()
            controller.onTouchesEnded?(held)
        }
        webView.addGestureRecognizer(touches)
        controller.attach(webView)
        context.coordinator.update(twoPages: twoPages, pageTurns: pageTurns, insets: insets)
        applyInsets(to: webView)
        webView.loadHTMLString(html, baseURL: baseURL)
        context.coordinator.loadedHTML = html
        return container
    }

    func updateUIView(_ container: Container, context: Context) {
        let webView = container.webView
        applyBackground(to: webView)
        context.coordinator.update(twoPages: twoPages, pageTurns: pageTurns, insets: insets)
        applyInsets(to: webView)
        if context.coordinator.loadedHTML != html {
            context.coordinator.loadedHTML = html
            webView.loadHTMLString(html, baseURL: baseURL)
        }
    }

    /// Everything that can show around or behind the page (the view, its
    /// scroll view, and WebKit's own over-scroll colour) takes the theme's
    /// colour; otherwise the system background shows through while scrolling.
    private func applyBackground(to webView: WKWebView) {
        guard webView.backgroundColor != backgroundColor else { return }
        webView.backgroundColor = backgroundColor
        webView.scrollView.backgroundColor = backgroundColor
        webView.underPageBackgroundColor = backgroundColor
    }

    private func applyInsets(to webView: WKWebView) {
        // Two pages don't scroll: the page keeps clear of the bars itself.
        // It goes to the top on its own (`setLayout`), once it has noted
        // which passage the one column was showing.
        guard !twoPages else {
            webView.scrollView.contentInset = .zero
            return
        }
        // The bottom inset only grows: when the bottom bar hides, shrinking it
        // would shift the text at the end of the article.
        let bottom = max(insets.bottom, webView.scrollView.contentInset.bottom)
        let uiInsets = UIEdgeInsets(top: insets.top, left: 0, bottom: bottom, right: 0)
        guard webView.scrollView.contentInset != uiInsets else { return }
        let atTop = webView.scrollView.contentOffset.y <= -webView.scrollView.contentInset.top + 1
        webView.scrollView.contentInset = uiInsets
        webView.scrollView.verticalScrollIndicatorInsets = uiInsets
        if atTop {
            webView.scrollView.contentOffset.y = -uiInsets.top
        }
        controller.setTopInset(insets.top)
    }

    static func dismantleUIView(_ container: Container, coordinator _: Coordinator) {
        container.webView.configuration.userContentController.removeScriptMessageHandler(forName: "texthyper")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, UIGestureRecognizerDelegate {
        let controller: ReaderController
        var loadedHTML: String?
        private weak var webView: HighlightingWebView?
        private weak var slide: SlideRecognizer?
        private var swipes: [UISwipeGestureRecognizer] = []
        private var turner: PageTurner?
        private var twoPages = false
        private var pageTurns = true
        private var insets = EdgeInsets()

        init(controller: ReaderController) {
            self.controller = controller
        }

        func install(on webView: HighlightingWebView, in container: UIView, slide: SlideRecognizer) {
            self.webView = webView
            self.slide = slide
            turner = PageTurner(webView: webView, container: container, controller: controller)
            controller.onPagesChanged = { [weak self] in self?.turner?.picturesWentStale() }
            swipes = [UISwipeGestureRecognizer.Direction.left, .right].map { direction in
                let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swiped(_:)))
                swipe.direction = direction
                swipe.delegate = self
                webView.addGestureRecognizer(swipe)
                return swipe
            }
            webView.onLayout = { [weak self] in self?.placePages() }
            controller.onTurn = { [weak self] delta in self?.turn(delta) }
        }

        func update(twoPages: Bool, pageTurns: Bool, insets: EdgeInsets) {
            self.twoPages = twoPages
            self.pageTurns = pageTurns
            self.insets = insets
            // In two pages a sideways swipe turns the page, so it can't also
            // highlight; a long press still selects.
            slide?.isEnabled = !twoPages
            swipes.forEach { $0.isEnabled = twoPages }
            webView?.scrollView.isScrollEnabled = !twoPages
            turner?.curls = twoPages && pageTurns
            placePages()
        }

        /// The two pages meet at the middle of the window, which on an iPhone
        /// Duo is its fold, even when a bar down one side makes the web view
        /// itself off-centre. Where that leaves too little (a wide panel
        /// beside the reader), they are centred in the web view instead.
        private func placePages() {
            defer { turner?.place() }
            guard twoPages, let webView, webView.bounds.width > 0 else {
                controller.spread = nil
                return
            }
            let width = webView.bounds.width
            var left: CGFloat = 0, pagesWidth = width
            if let window = webView.window {
                let fold = webView.convert(CGPoint(x: window.bounds.midX, y: 0), from: window).x
                let half = min(fold, width - fold)
                if half * 2 >= width * 0.75 {
                    left = fold - half
                    pagesWidth = half * 2
                }
            }
            controller.spread = .init(left: left, width: pagesWidth, top: insets.top, bottom: insets.bottom)
        }

        /// With the page-turn animation the finger has the paper itself, and a
        /// swipe only turns the page when the paper wasn't ready for it.
        @objc func swiped(_ recognizer: UISwipeGestureRecognizer) {
            guard !controller.onSidewaysScroller else { return }
            turn(recognizer.direction == .left ? 1 : -1)
        }

        private func turn(_ delta: Int) {
            turner?.turn(delta)
        }

        // MARK: Selecting across pages

        /// A selection handle held still at the end of the right page (or
        /// the start of the left one) turns the page, as in a Kindle: the
        /// selection carries on onto the new pair as the finger moves. Moving
        /// the handle there, to pick the last word, starts the wait again, so
        /// only a deliberate hold turns. One turn per visit to the edge.
        private var edgeHold: Task<Void, Never>?
        private var heldEdge: Int?
        /// Where the finger came to rest in the edge, and whether this visit
        /// already turned the page.
        private var holdPoint: CGPoint?
        private var turnedThisVisit = false
        /// How far `main`'s padding keeps the text from the top and bottom of
        /// the pages, besides the bars (`ReaderPage.css`).
        private static let pagePadding: CGFloat = 34

        func touchMoved(from start: CGPoint, to point: CGPoint) {
            // A long press that hasn't moved yet is picking its first word.
            let moved = hypot(point.x - start.x, point.y - start.y) > 10
            let edge = moved ? edge(at: point) : nil
            if edge != heldEdge {
                heldEdge = edge
                turnedThisVisit = false
            } else if let holdPoint, hypot(point.x - holdPoint.x, point.y - holdPoint.y) < 8 {
                return
            }
            edgeHold?.cancel()
            holdPoint = point
            guard let edge, !turnedThisVisit else { return }
            edgeHold = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, heldEdge == edge, controller.hasSelection,
                      turner?.turnWhileSelecting(edge) == true else { return }
                turnedThisVisit = true
                UISelectionFeedbackGenerator().selectionChanged()
            }
        }

        func touchesEnded() {
            edgeHold?.cancel()
            heldEdge = nil
            holdPoint = nil
        }

        /// 1 at the foot of the right page, -1 at the head of the left one,
        /// while text is selected and there is a page that way.
        private func edge(at point: CGPoint) -> Int? {
            guard twoPages, controller.hasSelection, let spread = controller.spread, let webView else { return nil }
            let fold = spread.left + spread.width / 2
            let top = spread.top + Self.pagePadding
            let bottom = webView.bounds.height - spread.bottom - Self.pagePadding
            let edge: Int? = if point.x > fold, point.y > bottom - 24 {
                1
            } else if point.x < fold, point.y < top + 12 {
                -1
            } else {
                nil
            }
            return edge.flatMap { controller.canTurn($0) ? $0 : nil }
        }

        func gestureRecognizer(_: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer) -> Bool {
            true
        }

        /// A swipe waits until the paper's drag has let it go. Turning the page
        /// in the same moment the drag takes hold of the paper leaves the book
        /// without pages for it, which UIKit answers with an exception.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
            recognizer is UISwipeGestureRecognizer && other === turner?.drag
        }

        @objc func slid(_ recognizer: SlideRecognizer) {
            switch recognizer.state {
            case .began:
                UISelectionFeedbackGenerator().selectionChanged()
                controller.slide(from: recognizer.start, to: recognizer.location(in: recognizer.view))
            case .changed:
                controller.slide(from: recognizer.start, to: recognizer.location(in: recognizer.view))
            case .ended:
                controller.onSlideEnded?()
            case .cancelled, .failed:
                controller.cancelSlide()
            default:
                break
            }
        }

        func userContentController(_: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            controller.receive(body)
        }

        func webView(_: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
                controller.onOpenLink?(url)
                return .cancel
            }
            return .allow
        }

        func webView(_ webView: WKWebView, didFinish _: WKNavigation!) {
            controller.setTopInset(webView.scrollView.contentInset.top)
        }
    }
}
