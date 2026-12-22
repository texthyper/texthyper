import Foundation
import Testing
@testable import Texthyper

struct HowToSaveTests {
    @Test func theClipIsInTheApp() {
        #expect(Bundle.main.url(forResource: "how-to-save", withExtension: "mp4") != nil)
    }
}
