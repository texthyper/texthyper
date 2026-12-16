import SwiftUI

/// The article being read aloud, over the list and the reader: tap to open
/// it, pause, change the speed, or stop.
struct NowPlayingBar: View {
    let speaker: ArticleSpeaker
    let open: (String) -> Void

    var body: some View {
        if let item = speaker.item {
            HStack(spacing: 4) {
                Button {
                    open(item.articleID)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "waveform")
                            .symbolEffect(.variableColor.iterative, isActive: speaker.isPlaying)
                            .foregroundStyle(.secondary)
                            .opacity(speaker.isPreparing ? 0 : 1)
                            .overlay {
                                if speaker.isPreparing { ProgressView() }
                            }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Text(item.site)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the article")
                Menu {
                    Picker("Speed", selection: Bindable(speaker).rate) {
                        ForEach(ArticleSpeaker.Rate.allCases) { rate in
                            Text(rate.title).tag(rate)
                        }
                    }
                } label: {
                    Text(speaker.rate.title)
                        .font(.subheadline.monospacedDigit())
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Speed")
                Button {
                    speaker.togglePlayback()
                } label: {
                    Image(systemName: speaker.isPlaying ? "pause.fill" : "play.fill")
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(speaker.isPlaying ? "Pause" : "Play")
                Button {
                    speaker.stop()
                } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Stop")
            }
            .tint(.primary)
            .padding(.leading, 18)
            .padding(.trailing, 6)
            .padding(.vertical, 4)
            .glassEffect(.regular.interactive(), in: .capsule)
            .padding(.horizontal, 16)
            .frame(maxWidth: 520)
        }
    }
}
