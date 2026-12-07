#if DEBUG
    import os
    import QuartzCore

    /// `--hitches` (debug builds): logs how long the main thread stalled, so
    /// performance work can be measured before and after. Read it with
    /// `xcrun simctl spawn booted log stream --predicate 'category == "hitches"'`.
    @MainActor
    final class HitchMonitor: NSObject {
        static let shared = HitchMonitor()

        /// A frame gap longer than this counts as a stall.
        private static let threshold: CFTimeInterval = 0.05
        private static let window: CFTimeInterval = 5

        private let log = Logger(subsystem: "com.texthyper.app", category: "hitches")
        private var link: CADisplayLink?
        private var lastTimestamp: CFTimeInterval = 0
        private var windowStart: CFTimeInterval = 0
        private var window = Tally()
        private var total = Tally()

        private struct Tally {
            var stalled: CFTimeInterval = 0
            var longest: CFTimeInterval = 0
            var count = 0

            mutating func add(_ gap: CFTimeInterval) {
                stalled += gap
                longest = max(longest, gap)
                count += 1
            }

            var summary: String {
                "\(count) stalls, \(Int(stalled * 1000)) ms stalled, longest \(Int(longest * 1000)) ms"
            }
        }

        func start() {
            guard link == nil else { return }
            let link = CADisplayLink(target: self, selector: #selector(tick))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        @objc private func tick(_ link: CADisplayLink) {
            let now = link.timestamp
            defer { lastTimestamp = now }
            guard lastTimestamp > 0 else {
                windowStart = now
                return
            }
            let gap = now - lastTimestamp
            if gap > Self.threshold {
                window.add(gap)
                total.add(gap)
            }
            if now - windowStart >= Self.window {
                let message = "last \(Int(now - windowStart))s: \(window.summary) | total: \(total.summary)"
                log.notice("\(message, privacy: .public)")
                window = Tally()
                windowStart = now
            }
        }
    }
#endif
