import UIKit
import WebKit

/// Turns the page of the two-page layout. With the page-turn animation on,
/// the page is paper: it lifts where the finger takes hold of it, follows the
/// finger over the fold and falls onto the other side, or back if let go
/// early. Without it the next pair slides in.
///
/// The paper is UIKit's own page curl (`UIPageViewController`), laid over the
/// web view and shown only while a page turns. Its pages are pictures of the
/// web view: the pair showing and the pairs before and after it, taken ahead
/// of the turn (the web view shows each for a moment behind the picture of
/// the current one). The web view itself only ever jumps to its new page once
/// the paper has landed, so nothing in it (the selection, the highlights) has
/// to know about any of this.
@MainActor
final class PageTurner: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
    private weak var webView: WKWebView?
    private weak var container: UIView?
    private let controller: ReaderController
    private var book: UIPageViewController?
    /// The book's own drag, moved onto the web view.
    private(set) var drag: UIPanGestureRecognizer?
    /// Pictures of the pairs of pages, by number: the one showing and its neighbours.
    private var pictures: [Int: UIImage] = [:]
    /// The pictures no longer show what the pages look like (new layout, a highlight).
    private var stale = true
    private var refreshing: Task<Void, Never>?
    /// A page is turning, or pictures are being taken.
    private(set) var busy = false
    private var waiting: Int?

    /// Whether pages turn like paper.
    var curls = false {
        didSet {
            guard curls != oldValue else { return }
            if curls {
                openBook()
            } else {
                closeBook()
            }
        }
    }

    init(webView: WKWebView, container: UIView, controller: ReaderController) {
        self.webView = webView
        self.container = container
        self.controller = controller
    }

    // MARK: Turning

    /// A turn that didn't come from a finger on the paper: a tap on a page's
    /// edge, an arrow key, a swipe while the pictures weren't ready.
    func turn(_ delta: Int) {
        // Not while text is being selected: a handle dragged sideways is not a swipe.
        guard !controller.hasSelection else { return }
        // A turn asked for while a page is still turning follows it.
        guard !busy else {
            waiting = delta
            return
        }
        guard controller.canTurn(delta) else { return }
        busy = true
        let target = controller.page + delta
        if let book, hasPictures(for: target) {
            book.view.isHidden = false
            book.setViewControllers(sides(of: target), direction: delta > 0 ? .forward : .reverse, animated: true) { [weak self] _ in
                Task { await self?.land(on: target) }
            }
        } else {
            Task {
                let animated = !UIAccessibility.isReduceMotionEnabled
                await controller.turnPage(delta, animated: animated)
                if curls {
                    if animated {
                        try? await Task.sleep(for: .milliseconds(360))
                    }
                    pictures = [:]
                    await takePictures()
                }
                rest()
            }
        }
    }

    /// A selection handle held at the edge of the pages: the next pair slides
    /// in under it, with no paper (the pictures don't show the selection), and
    /// the selection carries on there.
    /// False when it can't turn (at either end, or mid-turn).
    @discardableResult
    func turnWhileSelecting(_ delta: Int) -> Bool {
        guard !busy, controller.canTurn(delta) else { return false }
        busy = true
        stale = true
        Task {
            await controller.turnPage(delta, animated: !UIAccessibility.isReduceMotionEnabled)
            rest()
        }
        return true
    }

    /// The paper is down on the pair `page`: the web view goes there too, and
    /// the pictures for the next turn are taken before it shows again.
    private func land(on page: Int) async {
        let delta = page - controller.page
        if delta != 0 {
            await controller.turnPage(delta, animated: false)
            await controller.drawn()
        }
        await takePictures()
        rest()
    }

    private func rest() {
        book?.view.isHidden = true
        busy = false
        if let next = waiting {
            waiting = nil
            turn(next)
        } else if curls, stale {
            refresh()
        }
    }

    // MARK: Pictures

    /// What the pages look like changed. The pictures are taken again once
    /// the changes have stopped coming.
    func picturesWentStale() {
        stale = true
        guard curls, !busy else { return }
        refresh()
    }

    private func refresh() {
        refreshing?.cancel()
        refreshing = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, curls, !busy, controller.isReady, controller.spread != nil, !controller.hasSelection else { return }
            busy = true
            pictures = [:]
            await takePictures()
            rest()
        }
    }

    private func hasPictures(for target: Int) -> Bool {
        curls && !stale && pictures[target] != nil && pictures[controller.page] != nil
    }

    /// Takes the pictures that are missing: of the pair showing, then, behind
    /// that picture, of the pairs either side of it.
    private func takePictures() async {
        guard let book, controller.spread != nil else { return }
        // Not before the page has noted where a turn left the reader: it
        // reads that off what is showing.
        await controller.settled()
        stale = false
        let page = controller.page
        pictures = pictures.filter { abs($0.key - page) <= 1 }
        if pictures[page] == nil {
            pictures[page] = await picture()
        }
        guard pictures[page] != nil else {
            stale = true
            return
        }
        book.setViewControllers(sides(of: page), direction: .forward, animated: false)
        let missing = [page + 1, page - 1].filter { (0 ..< controller.pages).contains($0) && pictures[$0] == nil }
        guard !missing.isEmpty else { return }
        book.view.isHidden = false
        // No touch reaches the web view while it shows other pages than the reader sees.
        webView?.isUserInteractionEnabled = false
        for neighbour in missing {
            await controller.peek(neighbour)
            await controller.drawn()
            pictures[neighbour] = await picture()
        }
        await controller.peek(nil)
        await controller.drawn()
        webView?.isUserInteractionEnabled = true
    }

    private func picture() async -> UIImage? {
        guard let webView, let book else { return nil }
        let configuration = WKSnapshotConfiguration()
        configuration.rect = book.view.frame
        return try? await webView.takeSnapshot(configuration: configuration)
    }

    // MARK: The book

    private func openBook() {
        guard let webView, let container else { return }
        let book = UIPageViewController(
            transitionStyle: .pageCurl, navigationOrientation: .horizontal,
            options: [.spineLocation: UIPageViewController.SpineLocation.mid.rawValue]
        )
        book.isDoubleSided = true
        book.dataSource = self
        book.delegate = self
        book.view.isHidden = true
        // Touches stay with the web view; only the drag that turns a page is
        // the book's, and it listens for it on the web view.
        book.view.isUserInteractionEnabled = false
        book.setViewControllers(sides(of: 0), direction: .forward, animated: false)
        container.addSubview(book.view)
        drag = book.gestureRecognizers.compactMap { $0 as? UIPanGestureRecognizer }.first
        if let drag {
            webView.addGestureRecognizer(drag)
        }
        self.book = book
        place()
    }

    private func closeBook() {
        refreshing?.cancel()
        if let drag {
            webView?.removeGestureRecognizer(drag)
        }
        drag = nil
        book?.willMove(toParent: nil)
        book?.view.removeFromSuperview()
        book?.removeFromParent()
        book = nil
        pictures = [:]
        stale = true
        busy = false
        waiting = nil
        webView?.isUserInteractionEnabled = true
    }

    /// The book lies over the two pages, its spine on the fold.
    func place() {
        guard let book, let container else { return }
        if book.parent == nil, let parent = container.nearestViewController {
            parent.addChild(book)
            book.didMove(toParent: parent)
        }
        guard let spread = controller.spread else { return }
        let frame = CGRect(x: spread.left, y: 0, width: spread.width, height: container.bounds.height)
        guard book.view.frame != frame else { return }
        book.view.frame = frame
        picturesWentStale()
    }

    private func sides(of page: Int) -> [UIViewController] {
        [side(of: page, right: false), side(of: page, right: true)]
    }

    private func side(of page: Int, right: Bool) -> PageSide {
        PageSide(page: page, right: right, picture: pictures[page], paper: webView?.backgroundColor)
    }

    // MARK: UIPageViewControllerDataSource

    // An open book is leaves with a page on each side: after a right-hand
    // page comes the left-hand page of the next pair, on its back.

    func pageViewController(_: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
        guard let side = viewController as? PageSide else { return nil }
        if !side.right {
            return self.side(of: side.page, right: true)
        }
        return canDrag(to: side.page + 1) ? self.side(of: side.page + 1, right: false) : nil
    }

    func pageViewController(_: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
        guard let side = viewController as? PageSide else { return nil }
        if side.right {
            return self.side(of: side.page, right: false)
        }
        return canDrag(to: side.page - 1) ? self.side(of: side.page - 1, right: true) : nil
    }

    /// Whether a finger may take hold of the paper: not while text is
    /// selected, nor on a block that scrolls sideways itself.
    private func canDrag(to target: Int) -> Bool {
        !busy && hasPictures(for: target) && !controller.hasSelection && !controller.onSidewaysScroller
    }

    // MARK: UIPageViewControllerDelegate

    func pageViewController(_ book: UIPageViewController, willTransitionTo _: [UIViewController]) {
        busy = true
        book.view.isHidden = false
    }

    func pageViewController(_ book: UIPageViewController, didFinishAnimating _: Bool, previousViewControllers _: [UIViewController], transitionCompleted completed: Bool) {
        guard completed, let page = (book.viewControllers?.first as? PageSide)?.page else {
            rest()
            return
        }
        Task { await land(on: page) }
    }

    func pageViewController(_: UIPageViewController, spineLocationFor _: UIInterfaceOrientation) -> UIPageViewController.SpineLocation {
        .mid
    }
}

/// One page of the book: the left or right half of a picture of the web view.
private final class PageSide: UIViewController {
    let page: Int
    let right: Bool
    private let picture: UIImage?
    private let paper: UIColor?

    init(page: Int, right: Bool, picture: UIImage?, paper: UIColor?) {
        self.page = page
        self.right = right
        self.picture = picture
        self.paper = paper
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let view = UIImageView(image: picture)
        view.contentMode = .scaleToFill
        view.layer.contentsRect = CGRect(x: right ? 0.5 : 0, y: 0, width: 0.5, height: 1)
        view.backgroundColor = paper
        self.view = view
    }
}

private extension UIView {
    var nearestViewController: UIViewController? {
        sequence(first: next, next: { $0?.next }).compactMap { $0 as? UIViewController }.first
    }
}
