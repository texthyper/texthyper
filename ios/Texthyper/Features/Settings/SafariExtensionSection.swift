import SafariServices
import SwiftUI

/// Whether the Safari extension that ships with the app is on, and the way to
/// its switch in Settings.
struct SafariExtensionSection: View {
    static let extensionIdentifier = "com.texthyper.app.safari"

    @Environment(\.scenePhase) private var scenePhase
    @State private var isEnabled: Bool?

    var body: some View {
        Section {
            if #available(iOS 26.2, *) {
                LabeledContent("Status", value: isEnabled.map { $0 ? "On" : "Off" } ?? "—")
                Button(isEnabled == true ? "Extension Settings" : "Turn On in Settings") {
                    SFSafariSettings.openExtensionsSettings(forIdentifiers: [Self.extensionIdentifier]) { _ in }
                }
            }
        } header: {
            Text("Safari Extension")
        } footer: {
            Text("Save the page you are reading from Safari's page menu, without opening the share sheet. It uses this app's login. Turn it on in Settings → Apps → Safari → Extensions.")
        }
        .task(id: scenePhase) {
            guard #available(iOS 26.2, *), scenePhase == .active else { return }
            isEnabled = try? await SFSafariExtensionManager.stateOfExtension(withIdentifier: Self.extensionIdentifier).isEnabled
        }
    }
}
