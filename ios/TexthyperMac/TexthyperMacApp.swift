import SafariServices
import SwiftUI

/// The Mac app exists to carry the Safari extension: one window that says
/// whether the extension is on and opens Safari's settings to turn it on.
@main
struct TexthyperMacApp: App {
    var body: some Scene {
        Window("Texthyper", id: "main") {
            ExtensionStatusView()
        }
        .windowResizability(.contentSize)
    }
}

struct ExtensionStatusView: View {
    static let extensionIdentifier = "com.texthyper.app.safari"
    /// The extension's login creates accounts, so App Review wants a way to
    /// delete one from the app; the Mac app has no account, so it links to
    /// the web settings.
    static let accountDeletionURL = URL(string: "https://app.texthyper.com/settings/account#delete_account")!

    @State private var isEnabled: Bool?
    @State private var error: String?

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("Texthyper for Safari")
                .font(.title2.bold())
            Text(status)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let error {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
            Button("Open Safari Settings…", action: openSafariSettings)
                .keyboardShortcut(.defaultAction)
                .padding(.top, 4)
            Link("Delete your Texthyper account…", destination: Self.accountDeletionURL)
                .font(.footnote)
                .padding(.top, 8)
        }
        .padding(32)
        .frame(width: 400)
        .task { await refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await refresh() }
        }
    }

    private var status: String {
        switch isEnabled {
        case true?:
            "Texthyper is on. Click its button in Safari's toolbar to save the page you are reading; the first click asks for your email to log in."
        case false?:
            "Turn on Texthyper in Safari Settings, under Extensions, then click its button in the toolbar to save the page you are reading."
        case nil:
            "Checking Safari…"
        }
    }

    private func refresh() async {
        do {
            isEnabled = try await SFSafariExtensionManager.stateOfSafariExtension(withIdentifier: Self.extensionIdentifier).isEnabled
        } catch {
            isEnabled = false
        }
    }

    private func openSafariSettings() {
        Task {
            do {
                try await SFSafariApplication.showPreferencesForExtension(withIdentifier: Self.extensionIdentifier)
                error = nil
            } catch {
                self.error = "Could not open Safari: \(error.localizedDescription)"
            }
        }
    }
}
