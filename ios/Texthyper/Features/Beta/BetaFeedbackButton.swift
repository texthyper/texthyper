import SwiftUI

/// Opens an email to us, or gives the address when there's no mail app.
struct BetaFeedbackButton: View {
    var title = "Send Feedback"
    var subject = BetaFeedback.betaSubject
    var onTap: () -> Void = {}
    @Environment(\.openURL) private var openURL
    @State private var hasNoMailApp = false

    var body: some View {
        Button(title, systemImage: "envelope") {
            onTap()
            openURL(BetaFeedback.emailURL(subject: subject)) { accepted in
                hasNoMailApp = !accepted
            }
        }
        .alert("No Mail App", isPresented: $hasNoMailApp) {
            Button("Copy Address") { UIPasteboard.general.string = BetaFeedback.address }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Send your feedback to \(BetaFeedback.address) from any email account.")
        }
    }
}
