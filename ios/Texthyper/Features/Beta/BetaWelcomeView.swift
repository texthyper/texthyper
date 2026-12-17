import SwiftUI

/// Shown once, the first time a TestFlight build opens.
struct BetaWelcomeView: View {
    @Environment(\.dismiss) private var dismiss
    /// The sheet is as tall as its content, and scrolls when the screen is shorter.
    @State private var height: CGFloat = 440

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("You're testing a beta")
                    .font(.display(40))
                    .tracking(-1)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("You get new features before everyone else, and your feedback shapes what ships. Some things may be buggy, and changes you make here are made to your real library.")
                    .foregroundStyle(.secondary)
                    .padding(.top, 16)
                Label {
                    Text("Something broken or confusing? Tap the envelope above your articles to email us. Screenshots help.")
                } icon: {
                    Image(systemName: "envelope")
                }
                .padding(.top, 20)
                Label {
                    Text("To switch back, install Texthyper from the App Store again. Your library stays.")
                } icon: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .padding(.top, 12)
                Button {
                    dismiss()
                } label: {
                    Text("Start Reading")
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.onYellow)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(.brandYellow)
                .padding(.top, 28)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 40)
            .padding(.bottom, 24)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
    }
}
