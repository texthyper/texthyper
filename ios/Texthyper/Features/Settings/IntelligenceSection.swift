import AVFoundation
import SwiftUI

/// Key points and reading aloud: the two that run on their own once on.
struct IntelligenceSection: View {
    @AppStorage(ReaderSettings.keyPointsKey) private var keyPoints = true
    @AppStorage(ArticleSpeaker.usePersonalVoiceKey) private var personalVoice = false
    @State private var personalVoiceDenied = false

    var body: some View {
        Section {
            if ArticleAssistant.isAvailable {
                Toggle("Key Points", isOn: $keyPoints)
                    .tint(.inkFill)
            }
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
        } header: {
            Text("Reading")
        } footer: {
            if personalVoiceDenied {
                Text("Texthyper can't use your Personal Voice. Create one in Settings → Accessibility → Personal Voice, and allow apps to request to use it.")
            } else if ArticleAssistant.isAvailable {
                Text("Key points are made by Apple Intelligence from the article's text, on this device or on Apple's Private Cloud Compute.")
            }
        }
    }
}
