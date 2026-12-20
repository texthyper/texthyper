import Foundation
import Testing
@testable import Texthyper

struct BetaFeedbackTests {
    @Test func emailCarriesVersionAndDevice() throws {
        let url = BetaFeedback.emailURL(version: "1.3.1 (300)", device: "iPhone18,1, iOS 27.2")
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "mailto")
        #expect(components.path == "hello@texthyper.com")
        let body = try #require(components.queryItems?.first { $0.name == "body" }?.value)
        #expect(body.contains("Texthyper 1.3.1 (300)\niPhone18,1, iOS 27.2"))
        #expect(components.queryItems?.first { $0.name == "subject" }?.value == "Texthyper beta feedback")
    }

    @Test func emailTakesASubject() throws {
        let url = BetaFeedback.emailURL(subject: "Texthyper feedback", version: "1.3.2 (1)", device: "iPhone18,1, iOS 27.2")
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.queryItems?.first { $0.name == "subject" }?.value == "Texthyper feedback")
    }
}
