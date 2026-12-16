import SwiftUI

/// Downloads the natural voices, and picks the one that reads English articles.
struct NaturalVoiceRows: View {
    let voices: NaturalVoices
    @AppStorage(NaturalVoices.choiceKey) private var choice = NaturalVoices.systemChoice

    var body: some View {
        ForEach(voices.offered) { NaturalVoiceRow(voice: $0) }
        if !voices.installed.isEmpty {
            Picker("English Voice", selection: $choice) {
                ForEach(voices.installed) { Text($0.name).tag($0.id) }
                Text("System Voice").tag(NaturalVoices.systemChoice)
            }
        }
    }
}

private struct NaturalVoiceRow: View {
    let voice: NaturalVoice
    @AppStorage(NaturalVoices.choiceKey) private var choice = NaturalVoices.systemChoice

    var body: some View {
        LabeledContent {
            switch voice.status {
            case .notInstalled, .failed:
                Button("Download") { voice.install() }
            case .downloading:
                Button("Cancel") { voice.cancelInstallation() }
            case .preparing:
                ProgressView()
            case .installed:
                Button("Remove", role: .destructive) {
                    if choice == voice.id { choice = NaturalVoices.systemChoice }
                    voice.remove()
                }
            }
        } label: {
            Text(voice.name)
            switch voice.status {
            case .notInstalled, .installed: Text(voice.detail)
            case .downloading(nil): Text("Downloading…")
            case let .downloading(fraction?): ProgressView(value: fraction)
            case .preparing: Text("Getting it ready for this device…")
            case .failed: Text("The download didn't finish. Try again.")
            }
        }
        .buttonStyle(.borderless)
    }
}
