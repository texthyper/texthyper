import SwiftUI

/// Shows how to save from Safari and how to put Texthyper first in the share
/// sheet, where iOS hides new apps at the end. The clip keeps playing in
/// picture in picture over Safari, so readers can follow along.
struct HowToSaveView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var clip = HowToSaveClip()

    /// The page in the clip, so both screens look the same.
    private static let practicePage = "https://en.wikipedia.org/wiki/Walden"

    @State private var size = CGSize.zero
    @State private var textHeight: CGFloat = 0
    @State private var actionHeight: CGFloat = 0

    /// Side by side on the open iPhone Duo, an iPad on its side and a turned iPhone.
    private var isWide: Bool {
        size.width > size.height
    }

    /// Beside the clip, or with the largest text sizes, the button follows the
    /// text. Otherwise it stays at the bottom of the screen.
    private var actionFollowsText: Bool {
        isWide || dynamicTypeSize.isAccessibilitySize
    }

    /// The clip gets the height the text leaves, so the page fits without
    /// scrolling. Only with large text does it stop shrinking and scroll.
    private var clipHeight: CGFloat {
        let free = isWide ? size.height - 48 : size.height - 56 - 24 - textHeight - 24 - (actionFollowsText ? 0 : actionHeight)
        return min(max(free, 220), 480)
    }

    var body: some View {
        // One layout that changes, not two: folding must keep the player that's floating.
        let layout = isWide ? AnyLayout(HStackLayout(spacing: 48)) : AnyLayout(VStackLayout(spacing: 24))
        ScrollView {
            layout {
                HowToSavePlayer(clip: clip)
                    .aspectRatio(HowToSaveClip.aspectRatio, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 28))
                    .overlay {
                        RoundedRectangle(cornerRadius: 28).strokeBorder(Color(.separator))
                    }
                    .frame(height: clipHeight)
                    .accessibilityLabel("Video: in Safari, tap the page button, then Share. Swipe the apps left, tap More, then Edit, and tap the plus by Texthyper.")

                VStack(alignment: isWide ? .leading : .center, spacing: 8) {
                    Text("Save from Safari")
                        .font(.display(38))
                        .tracking(-0.8)
                        .accessibilityAddTraits(.isHeader)
                    Text("Put Texthyper first in the share menu once, and saving takes a few taps from then on.")
                        .foregroundStyle(.secondary)
                    if actionFollowsText {
                        action.padding(.top, 20)
                    }
                }
                .multilineTextAlignment(isWide ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: isWide ? 340 : 472)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textHeight = $0 }
            }
            .padding(.horizontal, 24)
            .padding(.top, isWide ? 0 : 56)
            .frame(maxWidth: .infinity, minHeight: isWide ? size.height : nil)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            if !actionFollowsText {
                action
                    .frame(maxWidth: 472)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionHeight = $0 }
            }
        }
        // Outside the inset: its button comes and goes with the layout this decides.
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .overlay(alignment: .topTrailing) {
            Button("Close", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .padding(.horizontal, 20)
        }
        .background(Color(.systemBackground))
        .onAppear { clip.start(whileSpeaking: model.speaker.isPlaying) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                clip.resume()
            }
        }
        .onDisappear { clip.stop() }
    }

    /// Safari itself, since the clip shows Safari: a plain link opens the
    /// reader's default browser, or the Wikipedia app.
    private func openSafari() {
        openURL(URL(string: "x-safari-\(Self.practicePage)")!) { opened in
            if !opened {
                openURL(URL(string: Self.practicePage)!)
            }
        }
    }

    private var action: some View {
        VStack(spacing: 12) {
            Button {
                clip.float(then: openSafari)
            } label: {
                Text("Show Me in Safari")
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.onYellow)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Color.brandYellow, in: .capsule)
            }
            .buttonStyle(FullColorButtonStyle())
            .accessibilityIdentifier("show-in-safari")
            if clip.canFloat {
                Text("The video keeps playing while you try it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

#Preview {
    HowToSaveView()
        .environment(AppModel())
}
