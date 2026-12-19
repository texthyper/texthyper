import SwiftUI

/// Shown once to someone who highlighted before selecting text kept its menu:
/// what changed, and the choice to keep highlighting on lift.
struct SelectionIntroView: View {
    /// True to keep highlighting on lift.
    let onChoose: (Bool) -> Void
    /// The sheet is as tall as its content, and scrolls when the screen is shorter.
    @State private var height: CGFloat = 480

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Select first, then highlight")
                    .font(.display(40))
                    .tracking(-1)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("Selecting text no longer makes it a highlight. Lift your finger and pick Highlight or Note, next to Copy, Look Up and Translate.")
                    .foregroundStyle(.secondary)
                    .padding(.top, 16)
                Label {
                    Text("Sliding a finger sideways along a line still highlights it right away.")
                } icon: {
                    Image(systemName: "highlighter")
                }
                .padding(.top, 20)
                Label {
                    Text("You can change this later in Settings, under Reading.")
                } icon: {
                    Image(systemName: "gearshape")
                }
                .padding(.top, 12)
                Button {
                    onChoose(false)
                } label: {
                    Text("Use the New Way")
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.onYellow)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(.brandYellow)
                .padding(.top, 28)
                Button {
                    onChoose(true)
                } label: {
                    Text("Keep Highlighting When I Lift My Finger")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderless)
                .tint(.primary)
                .padding(.top, 8)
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

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        SelectionIntroView { _ in }
    }
}
