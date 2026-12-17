import SwiftUI

/// Opens an email to us, or gives the address when there's no mail app.
struct BetaFeedbackButton: View {
    @Environment(\.openURL) private var openURL
    @State private var hasNoMailApp = false

    var body: some View {
        Button("Send Feedback", systemImage: "envelope") {
            openURL(BetaFeedback.emailURL) { accepted in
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
