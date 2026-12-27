import SwiftData
import SwiftUI
import TexthyperKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("showSectionCounts") private var showCounts = true
    @AppStorage(ShareSettings.delayKey, store: AppGroup.defaults) private var shareDelay: ShareSettings.Delay = .normal
    @State private var confirmingSignOut = false
    @Query private var unsynced: [PendingChange]
    @State private var showingHowToSave = false
    @State private var storageSize: Int64 = 0

    var body: some View {
        NavigationStack {
            Form {
                if model.isBeta {
                    Section {
                        LabeledContent("Beta version", value: BetaFeedback.version)
                        BetaFeedbackButton()
                    } header: {
                        Text("TestFlight Beta")
                    } footer: {
                        Text("You get new versions before everyone else, so some things may not work yet. Feedback opens an email to us with your version and device filled in.")
                    }
                }

                Section("Account") {
                    LabeledContent("Email", value: model.settings.accountEmail ?? "—")
                    LabeledContent("Server") {
                        Text(model.serverMode == .fixtures ? "Bundled fixtures" : model.settings.serverURL.absoluteString)
                            .multilineTextAlignment(.trailing)
                    }
                    Button("Sign Out", role: .destructive) {
                        confirmingSignOut = true
                    }
                    if let email = model.settings.accountEmail {
                        NavigationLink {
                            DeleteAccountView(email: email) { dismiss() }
                        } label: {
                            Text("Delete Account").foregroundStyle(.red)
                        }
                    }
                }

                Section {
                    if model.isSyncing {
                        HStack {
                            Text("Syncing…")
                            Spacer()
                            ProgressView()
                        }
                    } else if let date = model.lastSyncedAt {
                        LabeledContent("Last synced", value: date, format: .relative(presentation: .named))
                    } else {
                        Text("Not synced yet")
                    }
                    if let error = model.lastSyncError {
                        Text(error).foregroundStyle(.red).font(.footnote)
                    }
                    Button("Sync Now") {
                        Task { await model.sync() }
                    }
                    .disabled(model.isSyncing)
                } header: {
                    Text("Sync")
                }

                Section {
                    Link("Import Library", destination: model.settings.importURL)
                } header: {
                    Text("Library")
                } footer: {
                    Text("Bring your articles from Pocket, Instapaper, Readwise, and other apps. Opens Texthyper on the web, where you sign in with the same email.")
                }

                Section("Appearance") {
                    Toggle("Section Counts", isOn: $showCounts)
                        .tint(.inkFill)
                }

                IntelligenceSection()

                Section {
                    Button("How to Save from Safari") { showingHowToSave = true }
                    Picker("Save Delay", selection: $shareDelay) {
                        ForEach(ShareSettings.Delay.allCases) { delay in
                            Text(delay.title).tag(delay)
                        }
                    }
                } header: {
                    Text("Share Sheet")
                } footer: {
                    Text("How long the Saved screen stays up after you share a link, so you can tag, move or archive it.")
                }

                SafariExtensionSection()

                Section("Storage") {
                    LabeledContent("Offline articles", value: ByteCountFormatter.string(fromByteCount: storageSize, countStyle: .file))
                }

                Section {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fullScreenCover(isPresented: $showingHowToSave) { HowToSaveView() }
            .confirmationDialog("Sign out and remove the offline copies from this device?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
                Button("Sign Out", role: .destructive) {
                    Task {
                        await model.signOut()
                        dismiss()
                    }
                }
            } message: {
                if !unsynced.isEmpty {
                    Text(unsynced.count == 1 ? "1 change hasn't synced yet and will be lost." : "\(unsynced.count) changes haven't synced yet and will be lost.")
                }
            }
            .task {
                let storage = model.storage
                storageSize = await Task.detached { storage.totalSize() }.value
            }
        }
    }
}
