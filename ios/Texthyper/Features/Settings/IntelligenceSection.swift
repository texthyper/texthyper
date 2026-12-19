import AVFoundation
import SwiftUI

/// How selecting text works, key points, and reading aloud.
struct IntelligenceSection: View {
    @Environment(AppModel.self) private var model
    @AppStorage(ReaderSettings.highlightOnLiftKey) private var highlightOnLift = false
    @AppStorage(ReaderSettings.keyPointsKey) private var keyPoints = false
    @AppStorage(ArticleSpeaker.enabledKey) private var listen = false
    @AppStorage(ArticleSpeaker.usePersonalVoiceKey) private var personalVoice = false
    @State private var personalVoiceDenied = false

    private static let liftFooter = String(localized: "Highlighting when you lift your finger makes selected text a highlight right away, without the menu for copying or looking it up.")

    var body: some View {
        Section {
            Toggle("Highlight When I Lift My Finger", isOn: $highlightOnLift)
                .tint(.inkFill)
            if ArticleAssistant.isAvailable {
                Toggle("Key Points on Every Article", isOn: $keyPoints)
                    .tint(.inkFill)
            }
            Toggle("Listen (Beta)", isOn: $listen)
                .tint(.inkFill)
            if listen {
                NaturalVoiceRows(voices: model.speaker.naturalVoices)
                Toggle("Read Aloud in My Personal Voice", isOn: $personalVoice)
                    .tint(.inkFill)
                    .onChange(of: personalVoice) { _, on in
                        guard on else { return }
                        Task {
                            let status = await AVSpeechSynthesizer.requestPersonalVoiceAuthorization()
                            if status != .authorized {
                                personalVoice = false
                                personalVoiceDenied = true
                            }
                        }
                    }
            }
        } header: {
            Text("Reading")
        } footer: {
            if personalVoiceDenied {
                Text("\(Self.liftFooter) Texthyper can't use your Personal Voice. Create one in Settings → Accessibility → Personal Voice, and allow apps to request to use it.")
            } else if ArticleAssistant.isAvailable {
                Text("\(Self.liftFooter) Key points are made by Apple Intelligence from the article's text, on this device or on Apple's Private Cloud Compute. Without this setting, they're in the reader's More menu. Listen adds a button that reads the article aloud in the device's voice.")
            } else {
                Text("\(Self.liftFooter) Listen adds a button that reads the article aloud in the device's voice.")
            }
        }
    }
}
