import AVFoundation
import StoreKit
import SwiftUI
import TexthyperKit

/// After a major update, full screen: a page per new feature with a short clip
/// of it, then a page asking for a review. Everyone gets the same review page,
/// with no "are you enjoying it?" gate in front (App Store guideline 5.6.1).
/// Every page closes with the X.
struct WhatsNewView: View {
    let release: WhatsNew.Release
    /// Counts what the screens did (`PromptEvent`).
    let record: (PromptEvent.Prompt, PromptEvent.Name) -> Void
    /// Fixed when the screen opens: tapping Rate starts the cooldown, which
    /// mustn't take the review page away while it's showing.
    @State private var asksForReview: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var page = 0

    init(release: WhatsNew.Release, asksForReview: Bool, record: @escaping (PromptEvent.Prompt, PromptEvent.Name) -> Void) {
        self.release = release
        self.record = record
        _asksForReview = State(initialValue: asksForReview)
    }

    private var palette: Palette {
        colorScheme == .dark ? .dark : .light
    }

    private var pageCount: Int {
        release.items.count + (asksForReview ? 1 : 0)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            TabView(selection: $page) {
                ForEach(Array(release.items.enumerated()), id: \.element.id) { index, item in
                    FeaturePage(version: release.version, item: item, isCurrent: page == index)
                        .tag(index)
                }
                if asksForReview {
                    ReviewPage(record: record)
                        .tag(release.items.count)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .safeAreaInset(edge: .bottom) {
                if page < release.items.count {
                    footer
                }
            }

            Button("Close", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .tint(palette.ink)
                .padding(.horizontal, 20)
        }
        .foregroundStyle(palette.ink)
        .background { Backdrop() }
        .environment(\.whatsNewPalette, palette)
        .onAppear { record(.whatsNew, .shown) }
        .onChange(of: page) { _, page in
            if asksForReview, page == release.items.count {
                record(.review, .shown)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 20) {
            HStack(spacing: 8) {
                ForEach(0 ..< pageCount, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? palette.ink : palette.ink.opacity(0.25))
                        .frame(width: index == page ? 20 : 8, height: 8)
                }
            }
            .animation(.smooth(duration: 0.25), value: page)
            .accessibilityHidden(true)

            let isLast = page == pageCount - 1
            PrimaryButton(title: isLast ? "Start Reading" : "Continue") {
                if isLast {
                    dismiss()
                } else {
                    withAnimation(.smooth(duration: 0.35)) { page += 1 }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
    }
}

/// One new feature: its clip, then what it does.
private struct FeaturePage: View {
    let version: String
    let item: WhatsNew.Item
    let isCurrent: Bool
    @Environment(\.whatsNewPalette) private var palette

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Text("New in \(version)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.pillText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(palette.pillFill, in: .capsule)

                LoopingVideo(name: item.video, isPlaying: isCurrent)
                    .aspectRatio(720.0 / 644.0, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 28))
                    .overlay {
                        RoundedRectangle(cornerRadius: 28).strokeBorder(palette.frame, lineWidth: palette.frameWidth)
                    }
                    .padding(.top, 28)
                    .accessibilityHidden(true)

                Text(item.title)
                    .font(.display(38))
                    .tracking(-0.8)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 32)
                Text(item.text)
                    .font(.body)
                    .foregroundStyle(palette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            .padding(.horizontal, 24)
            .padding(.top, 56)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// The review ask, from Marc. The first tap asks for Apple's own rating card;
/// since Apple doesn't say whether it showed, the button then becomes "Write a
/// Review", which opens the App Store's review page.
private struct ReviewPage: View {
    let record: (PromptEvent.Prompt, PromptEvent.Name) -> Void
    @AppStorage("reviewRatedAt") private var reviewRatedAt: Double = 0
    /// When Rate last asked for Apple's card, as seconds since 1970, comma-separated.
    @AppStorage("reviewRequestedAt") private var reviewRequestedAt = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview
    @Environment(\.whatsNewPalette) private var palette
    @State private var askedThisTime = false

    private var requestDates: [Date] {
        reviewRequestedAt.split(separator: ",").compactMap { Double($0) }.map(Date.init(timeIntervalSince1970:))
    }

    private var writesReview: Bool {
        askedThisTime || !WhatsNew.usesSystemReview(requestedAt: requestDates)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Image(systemName: "laurel.leading")
                    ForEach(0 ..< 5, id: \.self) { _ in
                        Image(systemName: "star.fill").font(.title2)
                    }
                    Image(systemName: "laurel.trailing")
                }
                .font(.system(size: 52))
                .foregroundStyle(palette.laurels)
                .accessibilityHidden(true)

                Text("Help Texthyper grow")
                    .font(.display(40))
                    .tracking(-0.8)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 20)

                note
                    .padding(.top, 28)

                ForEach(WhatsNew.quotes) { quote in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("“\(quote.text)”")
                        Text(quote.name).font(.footnote).foregroundStyle(palette.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(palette.noteFill, in: .rect(cornerRadius: 20))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20).strokeBorder(palette.noteRing, lineWidth: palette.frameWidth)
                    }
                    .padding(.top, 12)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 56)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center, for: .alignment)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                BetaFeedbackButton(title: "Not happy? Send feedback", subject: "Texthyper feedback") {
                    record(.review, .feedback)
                }
                .labelStyle(.titleOnly)
                .buttonStyle(.borderless)
                .font(.subheadline.weight(.medium))
                .tint(palette.muted)
                .padding(.vertical, 10)

                PrimaryButton(title: writesReview ? "Write a Review" : "Rate Texthyper", action: rate)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image("Marc")
                    .resizable()
                    .frame(width: 36, height: 36)
                    .clipShape(.circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Marc").fontWeight(.semibold)
                    Text("Maker of Texthyper").font(.footnote).foregroundStyle(palette.muted)
                }
            }
            Text("Texthyper is free, so a review is the best way to support it. It also helps other readers find it. Thanks for reading with it.")
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(palette.noteFill, in: .rect(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22).strokeBorder(palette.noteRing, lineWidth: palette.frameWidth)
        }
    }

    private func rate() {
        reviewRatedAt = Date.now.timeIntervalSince1970
        if writesReview {
            record(.review, .rated)
            openURL(WhatsNew.appStoreReviewURL)
            dismiss()
        } else {
            record(.review, .requested)
            let recent = requestDates.filter { Date.now.timeIntervalSince($0) < 365 * 24 * 60 * 60 }
            reviewRequestedAt = (recent + [.now]).map { String(Int($0.timeIntervalSince1970)) }.joined(separator: ",")
            requestReview()
            withAnimation(.smooth(duration: 0.3).delay(0.6)) { askedThisTime = true }
        }
    }
}

private struct PrimaryButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.whatsNewPalette) private var palette

    var body: some View {
        Button(action: action) {
            Text(title)
                .fontWeight(.semibold)
                .foregroundStyle(palette.buttonText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(palette.buttonFill)
    }
}

/// The homepage's look: the highlighter's yellow, full bleed, with black ink
/// and black-outlined cards. In the dark the page stays black and the yellow
/// comes back as the accent, as on the website.
struct Palette {
    var background: Color
    var ink: Color
    var muted: Color
    var buttonFill: Color
    var buttonText: Color
    var pillFill: Color
    var pillText: Color
    var frame: Color
    var frameWidth: CGFloat
    var noteFill: Color
    var noteRing: Color
    var laurels: Color
    var glows: Bool

    static let light = Palette(
        background: .brandYellow, ink: .onYellow, muted: Color(red: 0.29, green: 0.25, blue: 0),
        buttonFill: .onYellow, buttonText: .white, pillFill: .onYellow, pillText: .brandYellow,
        frame: .onYellow, frameWidth: 1.5, noteFill: .white, noteRing: .onYellow,
        laurels: .onYellow, glows: false
    )

    static let dark = Palette(
        background: .black, ink: .white, muted: Color(white: 0.62),
        buttonFill: .brandYellow, buttonText: .onYellow, pillFill: .brandYellow, pillText: .onYellow,
        frame: Color(white: 1, opacity: 0.16), frameWidth: 1, noteFill: Color.brandYellow.opacity(0.14),
        noteRing: Color.brandYellow.opacity(0.45), laurels: .brandYellow, glows: true
    )
}

extension EnvironmentValues {
    @Entry var whatsNewPalette = Palette.light
}

/// The page colour; in the dark, a soft yellow light from the bottom.
private struct Backdrop: View {
    @Environment(\.whatsNewPalette) private var palette

    var body: some View {
        palette.background
            .overlay(alignment: .bottom) {
                if palette.glows {
                    RadialGradient(colors: [Color.brandYellow.opacity(0.28), .clear], center: .bottom, startRadius: 0, endRadius: 460)
                        .frame(height: 520)
                }
            }
            .ignoresSafeArea()
    }
}

/// A muted clip from the app bundle, looping while its page is on screen.
/// With Reduce Motion on, it holds still on the finished result.
private struct LoopingVideo: UIViewRepresentable {
    let name: String
    let isPlaying: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp4") else { return view }
        let item = AVPlayerItem(url: url)
        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        context.coordinator.looper = AVPlayerLooper(player: player, templateItem: item)
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PlayerView, context _: Context) {
        guard let player = view.playerLayer.player else { return }
        if reduceMotion {
            player.pause()
            if let item = player.currentItem {
                Task {
                    let duration = try? await item.asset.load(.duration)
                    await player.seek(to: (duration ?? .zero) - CMTime(value: 1, timescale: 10))
                }
            }
        } else if isPlaying {
            player.play()
        } else {
            player.pause()
            player.seek(to: .zero)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        var looper: AVPlayerLooper?
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass {
            AVPlayerLayer.self
        }

        var playerLayer: AVPlayerLayer {
            layer as! AVPlayerLayer
        }
    }
}

#Preview {
    Color.clear.fullScreenCover(isPresented: .constant(true)) {
        WhatsNewView(release: WhatsNew.release, asksForReview: true) { _, _ in }
    }
}
