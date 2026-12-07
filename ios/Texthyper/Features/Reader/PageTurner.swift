import UIKit
import WebKit

/// Turns the page of the two-page layout: the next pair slides in, or, with
/// the page-turn animation on, the page on the side being left lifts off and
/// turns over the fold onto the other side, as paper would.
///
/// The turning page is two pictures of the web view, one taken before the
/// page changes and one after, each cut in half at the fold. The web view
/// itself is not touched, so nothing about it (the selection, the highlights)
/// has to know.
@MainActor
final class PageTurner {
    private weak var webView: WKWebView?
    private let controller: ReaderController
    private var turning = false
    private var waiting: Int?

    init(webView: WKWebView, controller: ReaderController) {
        self.webView = webView
        self.controller = controller
    }

    func turn(_ delta: Int, flip: Bool) {
        // Not while text is being selected: a handle dragged sideways is not a swipe.
        guard let webView, !controller.hasSelection else { return }
        // A turn asked for while a page is still turning follows it.
        guard !turning else {
            waiting = delta
            return
        }
        guard controller.canTurn(delta) else { return }
        turning = true
        Task {
            if flip {
                await self.flip(delta, in: webView)
            } else {
                await controller.turnPage(delta, animated: !UIAccessibility.isReduceMotionEnabled)
            }
            turning = false
            if let next = waiting {
                waiting = nil
                turn(next, flip: flip)
            }
        }
    }

    private func flip(_ delta: Int, in webView: WKWebView) async {
        guard let spread = controller.spread, let before = try? await webView.takeSnapshot(configuration: nil) else {
            await controller.turnPage(delta, animated: true)
            return
        }
        // Beside the web view rather than in it, so it can't end up in the second picture.
        let stage = PageTurnStage(frame: webView.frame, fold: spread.fold, showing: before)
        webView.superview?.addSubview(stage)
        defer { stage.removeFromSuperview() }
        guard await controller.turnPage(delta, animated: false) else { return }
        await controller.drawn()
        guard let after = try? await webView.takeSnapshot(configuration: nil) else { return }
        await stage.turn(to: after, forward: delta > 0)
    }
}

/// Covers the web view while a page turns.
private final class PageTurnStage: UIView {
    private let fold: CGFloat
    private let before: UIImage
    private let cover: UIImageView

    init(frame: CGRect, fold: CGFloat, showing before: UIImage) {
        self.fold = fold
        self.before = before
        cover = UIImageView(image: before)
        super.init(frame: frame)
        cover.frame = bounds
        addSubview(cover)
        // Touches go on to the web view: a second swipe turns the next page.
        isUserInteractionEnabled = false
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 1800
        layer.sublayerTransform = perspective
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Going forward the right-hand page lifts and comes down on the left,
    /// showing the next left-hand page on its back; going back, the mirror image.
    func turn(to after: UIImage, forward: Bool) async {
        let left = CGRect(x: 0, y: 0, width: fold, height: bounds.height)
        let right = CGRect(x: fold, y: 0, width: bounds.width - fold, height: bounds.height)
        let leaving = forward ? right : left, landingSide = forward ? left : right
        // What lies flat throughout: the old page on the side the turning
        // page lands on, the new one on the side it leaves.
        let covered = Half(before, showing: landingSide, fold: fold)
        let revealed = Half(after, showing: leaving, fold: fold)
        let rising = Half(before, showing: leaving, fold: fold)
        let landing = Half(after, showing: landingSide, fold: fold)
        [covered, revealed, rising, landing].forEach(addSubview)
        cover.removeFromSuperview()

        let upright = CGFloat.pi / 2
        landing.transform3D = CATransform3DMakeRotation(forward ? upright : -upright, 0, 1, 0)
        landing.isHidden = true
        landing.shade.alpha = 0.22
        revealed.shade.alpha = 0.18

        await animate(0.19, .easeIn) {
            rising.transform3D = CATransform3DMakeRotation(forward ? -upright : upright, 0, 1, 0)
            rising.shade.alpha = 0.22
            revealed.shade.alpha = 0.06
        }
        rising.isHidden = true
        landing.isHidden = false
        await animate(0.24, .easeOut) {
            landing.transform3D = CATransform3DIdentity
            landing.shade.alpha = 0
            revealed.shade.alpha = 0
            covered.shade.alpha = 0.14
        }
    }

    private func animate(_ duration: TimeInterval, _ curve: UIView.AnimationCurve, _ changes: @escaping () -> Void) async {
        await withCheckedContinuation { continuation in
            let animator = UIViewPropertyAnimator(duration: duration, curve: curve, animations: changes)
            animator.addCompletion { _ in continuation.resume() }
            animator.startAnimation()
        }
    }

    /// One side of a picture of the web view, hinged at the fold.
    private final class Half: UIView {
        let shade = UIView()

        init(_ image: UIImage, showing rect: CGRect, fold: CGFloat) {
            super.init(frame: rect)
            clipsToBounds = true
            let picture = UIImageView(image: image)
            picture.frame = CGRect(x: -rect.minX, y: 0, width: image.size.width, height: image.size.height)
            addSubview(picture)
            shade.frame = bounds
            shade.backgroundColor = .black
            shade.alpha = 0
            addSubview(shade)
            layer.anchorPoint = CGPoint(x: rect.minX < fold ? 1 : 0, y: 0.5)
            layer.position = CGPoint(x: fold, y: rect.midY)
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
    }
}
