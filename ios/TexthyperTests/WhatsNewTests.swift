import Foundation
import Testing
@testable import Texthyper

struct WhatsNewTests {
    @Test func dueOnceTheAppReachesTheRelease() {
        #expect(!WhatsNew.isDue(release: "1.3.2", appVersion: "1.3.1", seenVersion: nil))
        #expect(WhatsNew.isDue(release: "1.3.2", appVersion: "1.3.2", seenVersion: nil))
        #expect(WhatsNew.isDue(release: "1.3.2", appVersion: "1.4", seenVersion: nil))
    }

    @Test func notAgainOnceSeen() {
        #expect(!WhatsNew.isDue(release: "1.3.2", appVersion: "1.3.3", seenVersion: "1.3.2"))
        #expect(WhatsNew.isDue(release: "1.10", appVersion: "1.10", seenVersion: "1.9"))
    }

    @Test func reviewWaitsOutTheCooldownAfterRating() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(WhatsNew.asksForReview(lastRatedAt: nil, now: now))
        #expect(!WhatsNew.asksForReview(lastRatedAt: now.addingTimeInterval(-30 * 24 * 60 * 60), now: now))
        #expect(WhatsNew.asksForReview(lastRatedAt: now.addingTimeInterval(-WhatsNew.reviewCooldown), now: now))
    }

    @Test func ratingCardThreeTimesAYearThenTheAppStore() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 24 * 60 * 60
        #expect(WhatsNew.usesSystemReview(requestedAt: [], now: now))
        #expect(WhatsNew.usesSystemReview(requestedAt: [now, now.addingTimeInterval(-10 * day)], now: now))
        #expect(!WhatsNew.usesSystemReview(requestedAt: [now, now.addingTimeInterval(-10 * day), now.addingTimeInterval(-200 * day)], now: now))
        #expect(WhatsNew.usesSystemReview(requestedAt: [now, now.addingTimeInterval(-10 * day), now.addingTimeInterval(-400 * day)], now: now))
    }

    @Test func everyClipIsInTheApp() {
        for item in WhatsNew.release.items {
            #expect(Bundle.main.url(forResource: item.video, withExtension: "mp4") != nil, "\(item.video).mp4")
        }
    }

    @Test func reviewLinkOpensTheWriteAReviewPage() {
        #expect(WhatsNew.appStoreReviewURL.absoluteString.hasSuffix("?action=write-review"))
    }
}
