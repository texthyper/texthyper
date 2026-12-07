import SwiftUI

/// Turns off swiping back while the reader is on screen: the swipe (anywhere
/// on the page since iOS 26) fired while dragging over text to select it.
/// The back button stays.
struct BackSwipeDisabler: UIViewControllerRepresentable {
    func makeUIViewController(context _: Context) -> Controller { Controller() }
    func updateUIViewController(_: Controller, context _: Context) {}

    final class Controller: UIViewController {
        private weak var disabledIn: UINavigationController?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            disabledIn = navigationController
            setBackSwipe(enabled: false)
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            setBackSwipe(enabled: true)
        }

        private func setBackSwipe(enabled: Bool) {
            disabledIn?.interactivePopGestureRecognizer?.isEnabled = enabled
            disabledIn?.interactiveContentPopGestureRecognizer?.isEnabled = enabled
        }
    }
}
